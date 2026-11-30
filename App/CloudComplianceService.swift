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

    // MARK: - 4. Hybrid Spatial Conditioned Area Classification (gemini-4-neon + Metric Anchors)

    private struct SpatialClassificationPayload: Decodable {
        struct ZoneItem: Decodable {
            let zoneName: String
            let spaceUseLabel: String
            let areaSqFt: Int
            let conditioning: String
            let windowToWallRatioPercent: Int
            let hvacVisualEvidence: String
        }

        let zones: [ZoneItem]
        let summaryNote: String
    }

    static func classifySpatialZonesWithGemini(
        building: EBEWEBuilding,
        videoURL: URL?,
        snapshotJPEGs: [Data]
    ) async throws -> (zones: [SpatialZoneRecord], summaryNote: String, telemetry: InferenceTelemetry) {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let clock = ContinuousClock()
        let start = clock.now

        let schema = Schema.object(
            properties: [
                "summaryNote": .string(description: "Concise 1-2 sentence explanation of % heated, % cooled, WWR, and parking carve-out."),
                "zones": .array(
                    items: .object(
                        properties: [
                            "zoneName": .string(description: "Name of building zone."),
                            "spaceUseLabel": .string(description: "ESPM / ASHRAE space use label."),
                            "areaSqFt": .integer(description: "Metric-anchored area in sq ft preserving CBC/LiDAR total."),
                            "conditioning": .enumeration(
                                values: ["heated_and_cooled", "heated_only", "cooled_only", "unconditioned", "enclosed_parking"],
                                description: "HVAC conditioning classification from visual diffusers, VAVs, chillers, or garage vents."
                            ),
                            "windowToWallRatioPercent": .integer(description: "Estimated WWR 0-95%."),
                            "hvacVisualEvidence": .string(description: "Concrete visual evidence observed in walkthrough or LiDAR anchor."),
                        ]
                    ),
                    description: "Conditioned and unconditioned zones summing to CBC Gross Floor Area."
                ),
            ]
        )

        let model = firebaseAI.generativeModel(
            modelName: cloudModelName,
            generationConfig: GenerationConfig(
                maxOutputTokens: nil,
                responseMIMEType: "application/json",
                responseSchema: schema
            ),
            systemInstruction: ModelContent(
                role: "system",
                parts: [TextPart("""
                You are a commercial building energy engineer performing an LA EBEWE + ASHRAE Standard 211 spatial conditioning audit.
                Preserve the metric-anchored zone square footages provided from Apple RoomPlan LiDAR and parcel/CBC records (do not invent arbitrary total sq ft).
                Classify each zone's HVAC conditioning status (heated_and_cooled, heated_only, cooled_only, unconditioned, or enclosed_parking) using visual HVAC evidence from walkthrough media and equipment logs.
                Carve out enclosed parking from ESPM Building GFA per EPA Portfolio Manager rules.
                """)]
            )
        )

        let existingZones = building.spatialZones.map { z in
            [
                "zoneName": z.zoneName,
                "spaceUseLabel": z.spaceUseLabel,
                "areaSqFt": z.areaSqFt,
                "source": z.measurementSource.rawValue,
                "wwrPercent": z.windowToWallRatioPercent,
            ] as [String: Any]
        }
        let contextObj: [String: Any] = [
            "buildingName": building.buildingName,
            "cbcGrossSqFt": building.cbcGrossSqFt,
            "espmGrossSqFt": building.espmGrossSqFt,
            "enclosedParkingSqFt": building.useDetails.completelyEnclosedParkingSqFt,
            "metricAnchoredZones": existingZones,
            "equipmentSummary": building.equipmentInventory.map { "\($0.tagName) (\($0.category.displayName), \($0.capacityLabel)) in \($0.roomOrZone)" },
        ]
        let ctxJSON = (try? JSONSerialization.data(withJSONObject: contextObj, options: [.prettyPrinted])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"

        var parts: [any Part] = [TextPart(ctxJSON)]
        if let videoURL, let vData = try? Data(contentsOf: videoURL), vData.count <= inlineLimitBytes {
            parts.append(InlineDataPart(data: vData, mimeType: "video/mp4"))
        }
        for jpeg in snapshotJPEGs.prefix(3) {
            parts.append(InlineDataPart(data: jpeg, mimeType: "image/jpeg"))
        }

        let response = try await model.generateContent([ModelContent(role: "user", parts: parts)])
        guard let text = response.text, let data = text.data(using: .utf8) else {
            throw HybridAIError.invalidCloudResponse
        }
        let decoded = try JSONDecoder().decode(SpatialClassificationPayload.self, from: data)
        let zones = decoded.zones.map { item in
            let existingSource = building.spatialZones.first(where: { $0.zoneName.caseInsensitiveCompare(item.zoneName) == .orderedSame })?.measurementSource
            return SpatialZoneRecord(
                zoneName: item.zoneName,
                spaceUseLabel: item.spaceUseLabel,
                areaSqFt: max(100, item.areaSqFt),
                conditioning: ConditioningType(rawValue: item.conditioning) ?? .heatedAndCooled,
                windowToWallRatioPercent: min(95, max(0, item.windowToWallRatioPercent)),
                measurementSource: existingSource == .lidarRoomPlan ? .lidarRoomPlan : .geminiClassified,
                hvacVisualEvidence: item.hvacVisualEvidence,
                walkTimestamp: nil
            )
        }

        let telemetry = InferenceTelemetry(
            taskName: "Spatial Conditioning Audit",
            routingMode: .onlyInCloud,
            engine: .cloudGemini,
            modelName: cloudModelName,
            latencyMs: elapsedMs(since: start, clock: clock),
            costLabel: "Cloud",
            fallbackReason: "Multimodal HVAC conditioning classification anchored on LiDAR/CBC area.",
            upgradedFromLocal: true
        )
        return (zones.isEmpty ? building.spatialZones : zones, decoded.summaryNote, telemetry)
    }

    // MARK: - 5. ASHRAE Standard 211 ECM & Guideline 0.2 RCx Financial Synthesizer

    private struct ECMSynthesisPayload: Decodable {
        struct MeasureItem: Decodable {
            let code: String
            let track: String
            let title: String
            let existingCondition: String
            let proposedAction: String
            let annualKWhSavings: Double
            let annualPeakKWSavings: Double
            let annualThermsSavings: Double
            let annualWaterGalSavings: Double
            let annualCostSavingsUSD: Double
            let estimatedCapexUSD: Double
            let simplePaybackYears: Double
            let annualMTCO2eReduction: Double
            let interactiveEffectNote: String
        }

        let measures: [MeasureItem]
    }

    static func synthesizeASHRAE211ECMsWithGemini(
        building: EBEWEBuilding,
        baseline: ASHRAE211BaselineReport
    ) async throws -> (measures: [ASHRAEConservationMeasure], telemetry: InferenceTelemetry) {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let clock = ContinuousClock()
        let start = clock.now

        let schema = Schema.object(
            properties: [
                "measures": .array(
                    items: .object(
                        properties: [
                            "code": .string(description: "Code like RCx-01, ECM-01, WCM-01."),
                            "track": .enumeration(values: ["rcx_no_low_cost", "capital_energy_retrofit", "water_retrofit"]),
                            "title": .string(description: "Concise ASHRAE Level II measure title."),
                            "existingCondition": .string(description: "Observed field condition from equipment/RCx logs."),
                            "proposedAction": .string(description: "Specific retrofit or Guideline 0.2 RCx action."),
                            "annualKWhSavings": .double(),
                            "annualPeakKWSavings": .double(),
                            "annualThermsSavings": .double(),
                            "annualWaterGalSavings": .double(),
                            "annualCostSavingsUSD": .double(),
                            "estimatedCapexUSD": .double(),
                            "simplePaybackYears": .double(),
                            "annualMTCO2eReduction": .double(),
                            "interactiveEffectNote": .string(description: "Explicit ASHRAE 211 interactive effects note."),
                        ]
                    ),
                    description: "4 to 6 prioritized ASHRAE Level II ECMs and Guideline 0.2 RCx measures."
                ),
            ]
        )

        let model = firebaseAI.generativeModel(
            modelName: cloudModelName,
            generationConfig: GenerationConfig(
                maxOutputTokens: nil,
                responseMIMEType: "application/json",
                responseSchema: schema
            ),
            systemInstruction: ModelContent(
                role: "system",
                parts: [TextPart("""
                You are a California Mechanical PE preparing an ASHRAE Standard 211 Level II Energy & Water Audit and ASHRAE Guideline 0.2 Retro-Commissioning measure schedule for LA EBEWE Phase II.
                Ground every measure in the building's real utility baseline, blended LADWP/SoCalGas tariffs, captured equipment inventory, water fixtures, and RCx observations.
                Return realistic savings, capex, simple payback (capex / annualCostSavingsUSD), MTCO2e reductions, and interactive effects notes.
                """)]
            )
        )

        let inputObj: [String: Any] = [
            "buildingName": building.buildingName,
            "espmGrossSqFt": building.espmGrossSqFt,
            "siteEUI": baseline.siteEUI,
            "annualElectricKWh": baseline.annualElectricKWh,
            "annualGasTherms": baseline.annualGasTherms,
            "annualWaterGallons": baseline.annualWaterGallons,
            "blendedElectricRate": baseline.blendedElectricRatePerKWh,
            "blendedGasRate": baseline.blendedGasRatePerTherm,
            "lightingPowerDensity": baseline.lightingPowerDensityWPerSqFt,
            "equipment": building.equipmentInventory.map { "\($0.tagName): \($0.manufacturer) \($0.capacityLabel) (\($0.roomOrZone), VFD=\($0.hasVFD))" },
            "waterFixtures": building.waterFixtures.map { "\($0.quantity)x \($0.kind.displayName) @ \($0.flowRateValue) \($0.flowRateUnit)" },
            "rcxFindings": building.rcxFindings.map { "\($0.title): \($0.observation)" },
        ]
        let inputJSON = (try? JSONSerialization.data(withJSONObject: inputObj, options: [.prettyPrinted])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"

        let response = try await model.generateContent([ModelContent(role: "user", parts: [TextPart(inputJSON)])])
        guard let text = response.text, let data = text.data(using: .utf8) else {
            throw HybridAIError.invalidCloudResponse
        }
        let decoded = try JSONDecoder().decode(ECMSynthesisPayload.self, from: data)
        let measures = decoded.measures.map { m in
            ASHRAEConservationMeasure(
                code: m.code,
                track: ConservationMeasureTrack(rawValue: m.track) ?? .capitalEnergyRetrofit,
                title: m.title,
                existingCondition: m.existingCondition,
                proposedAction: m.proposedAction,
                annualKWhSavings: m.annualKWhSavings,
                annualPeakKWSavings: m.annualPeakKWSavings,
                annualThermsSavings: m.annualThermsSavings,
                annualWaterGalSavings: m.annualWaterGalSavings,
                annualCostSavingsUSD: m.annualCostSavingsUSD,
                estimatedCapexUSD: m.estimatedCapexUSD,
                simplePaybackYears: m.simplePaybackYears > 0 ? m.simplePaybackYears : (m.estimatedCapexUSD / max(1, m.annualCostSavingsUSD)),
                annualMTCO2eReduction: m.annualMTCO2eReduction,
                interactiveEffectNote: m.interactiveEffectNote
            )
        }

        let telemetry = InferenceTelemetry(
            taskName: "ASHRAE Level II ECM Synthesis",
            routingMode: .onlyInCloud,
            engine: .cloudGemini,
            modelName: cloudModelName,
            latencyMs: elapsedMs(since: start, clock: clock),
            costLabel: "Cloud",
            fallbackReason: "Cross-system ECM & RCx financial engineering powered by gemini-4-neon.",
            upgradedFromLocal: false
        )
        return (measures.isEmpty ? ASHRAE211Engine.generateDeterministicMeasures(for: building, baseline: baseline) : measures, telemetry)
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
