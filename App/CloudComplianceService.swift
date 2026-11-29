import FirebaseAILogic
import FirebaseAuth
import FirebaseCore
import FirebaseStorage
import Foundation
import OSLog

/// Cloud-only multimodal and server-template compliance services powered by gemini-4-neon.
/// Never receives unredacted tenant lease or CISR documents.
@MainActor
enum CloudComplianceService {
    private static let logger = Logger(subsystem: "co.wattwalk", category: "cloud-compliance")
    private static let inlineLimitBytes = 14 * 1024 * 1024

    private static var firebaseAI: FirebaseAI {
        FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true)
    }

    private static var cloudModelName: String {
        RemoteConfigService.shared.cloudModelName
    }

    // MARK: - 1. Walkthrough Video & Snapshot Cross-Check

    private struct CrossCheckPayload: Decodable {
        struct FindingItem: Decodable {
            let category: String
            let title: String
            let detail: String
            let videoTimestamp: String?
            let recommendedFieldKey: String?
            let recommendedValue: String?
        }

        let overallSummary: String
        let findings: [FindingItem]
    }

    static func runWalkthroughCrossCheck(
        building: EBEWEBuilding,
        videoURL: URL?,
        snapshotJPEGs: [Data]
    ) async throws -> CrossCheckAudit {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let clock = ContinuousClock()
        let start = clock.now

        let crossCheckSchema = Schema.object(
            properties: [
                "overallSummary": .string(description: "2-3 sentence summary comparing on-device audit captures against the walkthrough video and snapshots."),
                "findings": .array(
                    items: .object(
                        properties: [
                            "category": .enumeration(
                                values: ["verified", "upgraded", "go_back_and_verify"],
                                description: "Reconciliation result category."
                            ),
                            "title": .string(description: "Short finding title."),
                            "detail": .string(description: "Specific discrepancy or verification explanation."),
                            "videoTimestamp": .string(description: "MM:SS timestamp in video if applicable.", nullable: true),
                            "recommendedFieldKey": .string(description: "Machine key for 1-tap fix if applicable.", nullable: true),
                            "recommendedValue": .string(description: "Recommended value to apply.", nullable: true),
                        ],
                        optionalProperties: ["videoTimestamp", "recommendedFieldKey", "recommendedValue"]
                    ),
                    description: "List of verified, upgraded, and go-back-and-verify findings."
                ),
            ]
        )

        let config = GenerationConfig(
            maxOutputTokens: nil,
            responseMIMEType: "application/json",
            responseSchema: crossCheckSchema
        )
        let model = firebaseAI.generativeModel(
            modelName: cloudModelName,
            generationConfig: config,
            systemInstruction: ModelContent(
                role: "system",
                parts: [TextPart(Prompts.walkthroughCrossCheckInstructions())]
            )
        )

        var parts: [any Part] = [TextPart(compactOnDeviceInventoryJSON(for: building))]

        var videoIncluded = false
        if let videoURL, let videoData = try? Data(contentsOf: videoURL) {
            if videoData.count <= inlineLimitBytes {
                parts.append(InlineDataPart(data: videoData, mimeType: "video/mp4"))
                videoIncluded = true
            } else {
                let uid = Auth.auth().currentUser?.uid ?? "local"
                let ref = Storage.storage().reference(withPath: "walkthroughs/\(uid)/\(UUID().uuidString).mp4")
                let metadata = StorageMetadata()
                metadata.contentType = "video/mp4"
                _ = try await ref.putFileAsync(from: videoURL, metadata: metadata)
                parts.append(FileDataPart(uri: "gs://\(ref.bucket)/\(ref.fullPath)", mimeType: "video/mp4"))
                videoIncluded = true
            }
        }

        let attachedJPEGs = Array(snapshotJPEGs.prefix(5))
        for jpeg in attachedJPEGs {
            parts.append(InlineDataPart(data: jpeg, mimeType: "image/jpeg"))
        }

        let response = try await model.generateContent([ModelContent(role: "user", parts: parts)])
        guard let text = response.text, let data = text.data(using: .utf8) else {
            throw HybridAIError.invalidCloudResponse
        }

        let decoded = try JSONDecoder().decode(CrossCheckPayload.self, from: data)
        let findings = decoded.findings.map { item in
            ReconciliationFinding(
                category: ReconciliationCategory(rawValue: item.category) ?? .goBackAndVerify,
                title: item.title,
                detail: item.detail,
                videoTimestamp: item.videoTimestamp,
                recommendedFieldKey: item.recommendedFieldKey,
                recommendedValue: item.recommendedValue,
                applied: false
            )
        }

        let ms = elapsedMs(since: start, clock: clock)
        let telemetry = InferenceTelemetry(
            taskName: "Walkthrough Cross-Check",
            routingMode: .onlyInCloud,
            engine: .cloudGemini,
            modelName: cloudModelName,
            latencyMs: ms,
            costLabel: "~$0.01",
            fallbackReason: nil,
            upgradedFromLocal: false
        )

        return CrossCheckAudit(
            ranAt: Date(),
            snapshotsReviewedCount: attachedJPEGs.count,
            videoReviewed: videoIncluded,
            tenantDocsKeptOnDeviceCount: building.privacyReceipts.count,
            overallSummary: decoded.overallSummary,
            findings: findings,
            telemetry: telemetry
        )
    }

    // MARK: - 2. Multi-Page Utility Bill PDF Parser

    private struct ParsedBillPDFPayload: Decodable {
        struct MeterRow: Decodable {
            let serviceAccountNumber: String
            let meterNumber: String
            let fuelType: String
            let billingStartDate: String
            let billingEndDate: String
            let daysInPeriod: Int
            let usageValue: Double
            let unit: String
            let multiplier: Double
            let costUSD: Double
            let isEstimated: Bool
        }

        let utilityProvider: String
        let accountNumber: String
        let meters: [MeterRow]
    }

    static func parseUtilityBillPDF(
        pdfData: Data,
        filename: String
    ) async throws -> (entries: [UtilityBillEntry], telemetry: InferenceTelemetry) {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let clock = ContinuousClock()
        let start = clock.now

        let billSchema = Schema.object(
            properties: [
                "utilityProvider": .string(description: "LADWP, SoCalGas, or Combined."),
                "accountNumber": .string(description: "Master 10-digit account number."),
                "meters": .array(
                    items: .object(
                        properties: [
                            "serviceAccountNumber": .string(description: "10-digit SA #."),
                            "meterNumber": .string(description: "Meter serial (exact 8 digits for SoCalGas/water, PM/M for LADWP electric)."),
                            "fuelType": .enumeration(values: ["Electric_Grid", "Natural_Gas", "Potable_Water", "Excluded_Sewer_Fire"]),
                            "billingStartDate": .string(description: "YYYY-MM-DD"),
                            "billingEndDate": .string(description: "YYYY-MM-DD"),
                            "daysInPeriod": .integer(description: "Number of billing days."),
                            "usageValue": .double(description: "Total billed usage after CT multiplier or SMALL+LARGE compound water dial sum."),
                            "unit": .enumeration(values: ["kWh", "HCF_ccf", "therms"]),
                            "multiplier": .double(description: "CT multiplier (e.g. 40) or 1."),
                            "costUSD": .double(description: "Dollar amount billed for this SA period."),
                            "isEstimated": .boolean(description: "True only if ESTIMATED or EST is printed."),
                        ]
                    ),
                    description: "All parsed Service Account billing periods across all pages."
                ),
            ]
        )

        let config = GenerationConfig(
            maxOutputTokens: nil,
            responseMIMEType: "application/json",
            responseSchema: billSchema
        )
        let instructions = Prompts.utilityBillPDFExtractionInstructions(
            variant: RemoteConfigService.shared.pdfPromptVariant
        )
        let model = firebaseAI.generativeModel(
            modelName: cloudModelName,
            generationConfig: config,
            systemInstruction: ModelContent(role: "system", parts: [TextPart(instructions)])
        )

        let pdfPart: any Part
        if pdfData.count <= inlineLimitBytes {
            pdfPart = InlineDataPart(data: pdfData, mimeType: "application/pdf")
        } else {
            let uid = Auth.auth().currentUser?.uid ?? "local"
            let ref = Storage.storage().reference(withPath: "bills/\(uid)/\(UUID().uuidString).pdf")
            let metadata = StorageMetadata()
            metadata.contentType = "application/pdf"
            _ = try await ref.putDataAsync(pdfData, metadata: metadata)
            pdfPart = FileDataPart(uri: "gs://\(ref.bucket)/\(ref.fullPath)", mimeType: "application/pdf")
        }

        let promptText = "Extract all Service Account meter billing rows from \(filename) matching the JSON schema."
        let response = try await model.generateContent([ModelContent(role: "user", parts: [TextPart(promptText), pdfPart])])
        guard let text = response.text, let data = text.data(using: .utf8) else {
            throw HybridAIError.invalidCloudResponse
        }

        let decoded = try JSONDecoder().decode(ParsedBillPDFPayload.self, from: data)
        let entries = decoded.meters.map { row in
            let provider: MeterUtilityProvider
            let isExcluded = row.fuelType == "Excluded_Sewer_Fire"
            switch row.fuelType {
            case "Natural_Gas":
                provider = .socalGas
            case "Potable_Water", "Excluded_Sewer_Fire":
                provider = .ladwpWater
            default:
                provider = .ladwpElectric
            }

            let normalizedUnit: String
            switch row.unit {
            case "HCF_ccf":
                normalizedUnit = "HCF"
            default:
                normalizedUnit = row.unit
            }

            return UtilityBillEntry(
                serviceAccountNumber: row.serviceAccountNumber,
                meterNumber: row.meterNumber,
                provider: provider,
                startDate: row.billingStartDate,
                endDate: row.billingEndDate,
                daysInPeriod: row.daysInPeriod,
                usage: row.usageValue,
                unit: normalizedUnit,
                multiplier: row.multiplier,
                costUSD: row.costUSD,
                isEstimated: row.isEstimated,
                isExcludedSewerOrFire: isExcluded,
                sourcePDFName: filename
            )
        }

        let ms = elapsedMs(since: start, clock: clock)
        let telemetry = InferenceTelemetry(
            taskName: "Multi-Page Bill PDF OCR",
            routingMode: .onlyInCloud,
            engine: .cloudGemini,
            modelName: cloudModelName,
            latencyMs: ms,
            costLabel: "~$0.01",
            fallbackReason: nil,
            upgradedFromLocal: false
        )

        return (entries, telemetry)
    }

    // MARK: - 3. Server Prompt Template DQC Remediation Audit

    static func runDQCRemediationAudit(
        building: EBEWEBuilding,
        issues: [ValidationIssue]
    ) async throws -> DQCAIRemediation {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let clock = ContinuousClock()
        let start = clock.now
        let templateID = RemoteConfigService.shared.dqcServerTemplateID
        let summaryJSON = compactDQCJSON(building: building, issues: issues)

        do {
            let templateModel = firebaseAI.templateGenerativeModel()
            let response = try await templateModel.generateContent(
                templateID: templateID,
                inputs: [
                    "buildingSummaryJson": summaryJSON,
                    "calendarYear": building.reportingYear,
                ]
            )
            if let text = response.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                let ms = elapsedMs(since: start, clock: clock)
                return DQCAIRemediation(
                    generatedAt: Date(),
                    usedServerTemplate: true,
                    templateID: templateID,
                    text: text,
                    telemetry: InferenceTelemetry(
                        taskName: "DQC Remediation Audit",
                        routingMode: .onlyInCloud,
                        engine: .serverPromptTemplate,
                        modelName: cloudModelName,
                        latencyMs: ms,
                        costLabel: "~$0.002",
                        fallbackReason: nil,
                        upgradedFromLocal: false
                    )
                )
            }
        } catch {
            logger.info("Server template \(templateID, privacy: .public) unavailable, using in-repo fallback: \(String(describing: error), privacy: .public)")
        }

        let model = firebaseAI.generativeModel(
            modelName: cloudModelName,
            generationConfig: nil,
            systemInstruction: ModelContent(
                role: "system",
                parts: [TextPart(Prompts.dqcRemediationFallbackInstructions())]
            )
        )
        let prompt = "Reporting year: \(building.reportingYear)\n\n\(summaryJSON)"
        let response = try await model.generateContent(prompt)
        guard let text = response.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            throw HybridAIError.invalidCloudResponse
        }

        let ms = elapsedMs(since: start, clock: clock)
        return DQCAIRemediation(
            generatedAt: Date(),
            usedServerTemplate: false,
            templateID: templateID,
            text: text,
            telemetry: InferenceTelemetry(
                taskName: "DQC Remediation Audit",
                routingMode: .onlyInCloud,
                engine: .cloudGemini,
                modelName: cloudModelName,
                latencyMs: ms,
                costLabel: "~$0.002",
                fallbackReason: "server template not provisioned; used in-repo prompt",
                upgradedFromLocal: false
            )
        )
    }

    // MARK: - Compact Non-PII Context Serializers

    private static func compactOnDeviceInventoryJSON(for building: EBEWEBuilding) -> String {
        let meters = building.meterScans.map { scan in
            [
                "provider": scan.provider.rawValue,
                "serial": scan.meterSerialNumber,
                "location": scan.locationNote,
                "confidencePercent": scan.confidencePercent,
                "status": scan.status.rawValue,
            ] as [String: Any]
        }
        let payload: [String: Any] = [
            "buildingName": building.buildingName,
            "normalizedBuildingID": building.normalizedBuildingID,
            "primaryType": building.primaryType.rawValue,
            "cbcGrossSqFt": building.cbcGrossSqFt,
            "espmGrossSqFt": building.espmGrossSqFt,
            "onDeviceMeterScans": meters,
            "onDeviceUseDetails": [
                "weeklyOperatingHours": building.useDetails.weeklyOperatingHours,
                "numberOfComputers": building.useDetails.numberOfComputers,
                "workersOnMainShift": building.useDetails.workersOnMainShift,
                "commercialRefrigerationUnits": building.useDetails.commercialRefrigerationUnits,
                "walkInCoolerCount": building.useDetails.walkInCoolerCount,
                "completelyEnclosedParkingSqFt": building.useDetails.completelyEnclosedParkingSqFt,
                "vacantGrossSqFt": building.useDetails.vacantGrossSqFt,
                "walkthroughNote": building.useDetails.walkthroughNote,
            ],
            "tenantDocsKeptStrictlyOnDevice": building.privacyReceipts.count,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted]),
              let json = String(data: data, encoding: .utf8)
        else { return "{}" }
        return json
    }

    private static func compactDQCJSON(building: EBEWEBuilding, issues: [ValidationIssue]) -> String {
        let activeBills = building.billEntries.filter { !$0.isExcludedSewerOrFire }
        let payload: [String: Any] = [
            "buildingName": building.buildingName,
            "rawBuildingID": building.rawBuildingID,
            "normalizedBuildingID": building.normalizedBuildingID,
            "postalCode": building.postalCode,
            "reportingYear": building.reportingYear,
            "cbcGrossSqFt": building.cbcGrossSqFt,
            "espmGrossSqFt": building.espmGrossSqFt,
            "ladbsFeePaid": building.checklist.ladbsRegistrationFeePaid,
            "activeBillRowsCount": activeBills.count,
            "excludedSewerFireRowsCount": building.billEntries.filter(\.isExcludedSewerOrFire).count,
            "meters": Array(Set(activeBills.map { "\($0.provider.rawValue):\($0.meterNumber)" })).sorted(),
            "issues": issues.map {
                [
                    "ruleID": $0.ruleID,
                    "severity": $0.severity.rawValue,
                    "title": $0.title,
                    "detail": $0.detail,
                ]
            },
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted]),
              let json = String(data: data, encoding: .utf8)
        else { return "{}" }
        return json
    }

    private static func elapsedMs(
        since start: ContinuousClock.Instant,
        clock: ContinuousClock
    ) -> Int {
        let duration = start.duration(to: clock.now)
        let ms = Int(duration.components.seconds * 1_000)
            + Int(duration.components.attoseconds / 1_000_000_000_000_000)
        return max(1, ms)
    }
}
