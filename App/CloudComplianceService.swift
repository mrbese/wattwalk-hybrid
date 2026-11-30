import AVFoundation
import CoreLocation
import FirebaseAILogic
import FirebaseAuth
import FirebaseCore
import FirebaseStorage
import Foundation
import OSLog
import UIKit

/// Cloud-only multimodal, tool-grounded, and server-template compliance services powered by
/// Gemini 4 (`gemini-4-neon` with automatic fallback to `gemini-4-hydrogen`).
/// Never receives unredacted tenant lease or CISR documents.
@MainActor
enum CloudComplianceService {
    private static let logger = Logger(subsystem: "co.wattwalk", category: "cloud-compliance")
    private static let inlineLimitBytes = 14 * 1024 * 1024
    private static let fallbackCloudModelName = "gemini-4-hydrogen"

    private static var firebaseAI: FirebaseAI {
        FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true)
    }

    private static var agentPlatformAI: FirebaseAI {
        FirebaseAI.firebaseAI(backend: .agentPlatform(location: "global"), useLimitedUseAppCheckTokens: true)
    }

    private static var cloudModelName: String {
        RemoteConfigService.shared.cloudModelName
    }

    // MARK: - Grounding & Verification Result Models

    struct MapsPlaceCitation: Identifiable, Sendable {
        let id = UUID()
        let title: String
        let url: URL?
        let placeID: String?
    }

    struct MapsVerificationResult: Sendable {
        let summary: String
        let places: [MapsPlaceCitation]
        let telemetry: InferenceTelemetry
    }

    struct WebSourceCitation: Identifiable, Sendable {
        let id = UUID()
        let title: String
        let url: URL?
        let domain: String?
    }

    struct EquipmentRebateLookupResult: Sendable {
        let summary: String
        let sources: [WebSourceCitation]
        let searchEntryPointHTML: String?
        let telemetry: InferenceTelemetry
    }

    struct PythonMathVerificationResult: Sendable {
        let summary: String
        let pythonCode: String?
        let pythonOutput: String?
        let thoughtSummary: String?
        let telemetry: InferenceTelemetry
    }

    // MARK: - Model Fallback & Full-HD Keyframe Helpers

    private static func withModelFallback<T>(
        _ operation: (String) async throws -> T
    ) async throws -> (result: T, modelUsed: String) {
        let primary = cloudModelName
        let candidates = primary == fallbackCloudModelName
            ? [primary]
            : [primary, fallbackCloudModelName]

        var lastError: Error = HybridAIError.invalidCloudResponse
        for modelName in candidates {
            do {
                let result = try await operation(modelName)
                return (result, modelName)
            } catch {
                lastError = error
                logger.info("Gemini call failed on \(modelName, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        throw lastError
    }

    private static func ensureSignedInUID() async -> String {
        if let uid = Auth.auth().currentUser?.uid {
            return uid
        }
        if let result = try? await Auth.auth().signInAnonymously() {
            return result.user.uid
        }
        return "local"
    }

    /// Extracts crisp 1920x1080 JPEG keyframes evenly spaced across a walkthrough video so tiny
    /// serial digits, CT multipliers, and equipment nameplates stay legible without lossy video shrinkage.
    static func extractFullHDKeyframes(
        from videoURL: URL,
        maxFrames: Int = 5
    ) async -> [(timestamp: String, jpeg: Data)] {
        guard maxFrames > 0 else { return [] }
        return await Task.detached(priority: .userInitiated) {
            let asset = AVURLAsset(url: videoURL)
            guard let duration = try? await asset.load(.duration),
                  duration.isNumeric,
                  duration.seconds > 0.2
            else { return [] }

            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 1920, height: 1920)
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.35, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.35, preferredTimescale: 600)

            let totalSeconds = duration.seconds
            let count = min(maxFrames, max(1, Int(ceil(totalSeconds / 2.0))))
            var frames: [(String, Data)] = []

            for i in 0..<count {
                let fraction = count == 1 ? 0.5 : (Double(i) + 0.5) / Double(count)
                let sec = min(max(0.1, totalSeconds * fraction), max(0.1, totalSeconds - 0.1))
                let cmTime = CMTime(seconds: sec, preferredTimescale: 600)
                if let result = try? await generator.image(at: cmTime) {
                    let uiImage = UIImage(cgImage: result.image)
                    if let jpeg = uiImage.jpegData(compressionQuality: 0.85) {
                        let mins = Int(sec) / 60
                        let remSecs = Int(sec) % 60
                        frames.append((String(format: "%d:%02d", mins, remSecs), jpeg))
                    }
                }
            }
            return frames
        }.value
    }

    // MARK: - 1. Walkthrough Video & Snapshot Cross-Check (Zero-Shrinkage Full-Res + 1080p Keyframes)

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
            responseSchema: crossCheckSchema,
            thinkingConfig: ThinkingConfig(thinkingLevel: .medium)
        )

        let baseJSONPart = TextPart(compactOnDeviceInventoryJSON(for: building))
        let attachedJPEGs = Array(snapshotJPEGs.prefix(5))
        let systemInstruction = ModelContent(
            role: "system",
            parts: [TextPart(Prompts.walkthroughCrossCheckInstructions())]
        )

        var videoReviewed = false
        var transportNote: String?
        var responseText: String?
        var modelUsed = cloudModelName

        let fileSizeBytes: Int = {
            guard let videoURL,
                  let attrs = try? FileManager.default.attributesOfItem(atPath: videoURL.path),
                  let size = attrs[.size] as? Int
            else { return 0 }
            return size
        }()

        if let videoURL, fileSizeBytes > inlineLimitBytes {
            // Untouched full-resolution upload to Firebase Storage + Agent Platform FileDataPart (up to 2 GiB).
            do {
                let uid = await ensureSignedInUID()
                let ref = Storage.storage().reference(withPath: "walkthroughs/\(uid)/\(UUID().uuidString).mp4")
                let metadata = StorageMetadata()
                metadata.contentType = "video/mp4"
                _ = try await ref.putFileAsync(from: videoURL, metadata: metadata)

                var parts: [any Part] = [
                    baseJSONPart,
                    FileDataPart(uri: "gs://\(ref.bucket)/\(ref.fullPath)", mimeType: "video/mp4"),
                ]
                for jpeg in attachedJPEGs {
                    parts.append(InlineDataPart(data: jpeg, mimeType: "image/jpeg"))
                }

                let (resp, used) = try await withModelFallback { candidate in
                    let model = agentPlatformAI.generativeModel(
                        modelName: candidate,
                        generationConfig: config,
                        systemInstruction: systemInstruction
                    )
                    return try await model.generateContent([ModelContent(role: "user", parts: parts)])
                }
                responseText = resp.text
                modelUsed = used
                videoReviewed = true
                transportNote = "Full-res Storage upload (\(fileSizeBytes / (1024 * 1024)) MB) via Agent Platform"
            } catch {
                logger.info("Storage/AgentPlatform large-video path failed, using 20 sharp 1080p keyframes: \(error.localizedDescription, privacy: .public)")
                let keyframes = await extractFullHDKeyframes(from: videoURL, maxFrames: 20)
                var parts: [any Part] = [baseJSONPart]
                for frame in keyframes {
                    parts.append(TextPart("Walkthrough frame at \(frame.timestamp):"))
                    parts.append(InlineDataPart(data: frame.jpeg, mimeType: "image/jpeg"))
                }
                for jpeg in attachedJPEGs {
                    parts.append(InlineDataPart(data: jpeg, mimeType: "image/jpeg"))
                }
                let (resp, used) = try await withModelFallback { candidate in
                    let model = firebaseAI.generativeModel(
                        modelName: candidate,
                        generationConfig: config,
                        systemInstruction: systemInstruction
                    )
                    return try await model.generateContent([ModelContent(role: "user", parts: parts)])
                }
                responseText = resp.text
                modelUsed = used
                videoReviewed = !keyframes.isEmpty
                transportNote = "Fallback: \(keyframes.count) sharp 1080p keyframes analyzed"
            }
        } else {
            var parts: [any Part] = [baseJSONPart]
            if let videoURL, let videoData = try? Data(contentsOf: videoURL) {
                parts.append(InlineDataPart(data: videoData, mimeType: "video/mp4"))
                let sharpFrames = await extractFullHDKeyframes(from: videoURL, maxFrames: 5)
                for frame in sharpFrames {
                    parts.append(TextPart("High-resolution nameplate keyframe at \(frame.timestamp):"))
                    parts.append(InlineDataPart(data: frame.jpeg, mimeType: "image/jpeg"))
                }
                videoReviewed = true
                transportNote = "Full video + \(sharpFrames.count) sharp 1080p keyframes"
            }
            for jpeg in attachedJPEGs {
                parts.append(InlineDataPart(data: jpeg, mimeType: "image/jpeg"))
            }

            let (resp, used) = try await withModelFallback { candidate in
                let model = firebaseAI.generativeModel(
                    modelName: candidate,
                    generationConfig: config,
                    systemInstruction: systemInstruction
                )
                return try await model.generateContent([ModelContent(role: "user", parts: parts)])
            }
            responseText = resp.text
            modelUsed = used
        }

        guard let text = responseText, let data = text.data(using: .utf8) else {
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
            modelName: modelUsed,
            latencyMs: ms,
            costLabel: "~$0.01",
            fallbackReason: transportNote,
            upgradedFromLocal: false
        )

        return CrossCheckAudit(
            ranAt: Date(),
            snapshotsReviewedCount: attachedJPEGs.count,
            videoReviewed: videoReviewed,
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
            responseSchema: billSchema,
            thinkingConfig: ThinkingConfig(thinkingLevel: .low)
        )
        let instructions = Prompts.utilityBillPDFExtractionInstructions(
            variant: RemoteConfigService.shared.pdfPromptVariant
        )
        let systemInstruction = ModelContent(role: "system", parts: [TextPart(instructions)])
        let promptText = "Extract all Service Account meter billing rows from \(filename) matching the JSON schema."

        var pdfPart: any Part
        var useAgentPlatform: Bool
        if pdfData.count <= inlineLimitBytes {
            pdfPart = InlineDataPart(data: pdfData, mimeType: "application/pdf")
            useAgentPlatform = false
        } else {
            do {
                let uid = await ensureSignedInUID()
                let ref = Storage.storage().reference(withPath: "bills/\(uid)/\(UUID().uuidString).pdf")
                let metadata = StorageMetadata()
                metadata.contentType = "application/pdf"
                _ = try await ref.putDataAsync(pdfData, metadata: metadata)
                pdfPart = FileDataPart(uri: "gs://\(ref.bucket)/\(ref.fullPath)", mimeType: "application/pdf")
                useAgentPlatform = true
            } catch {
                logger.info("Storage upload for large PDF failed, retrying inline via googleAI: \(error.localizedDescription, privacy: .public)")
                pdfPart = InlineDataPart(data: pdfData, mimeType: "application/pdf")
                useAgentPlatform = false
            }
        }

        let response: GenerateContentResponse
        let modelUsed: String
        do {
            let result = try await withModelFallback { candidate in
                let ai = useAgentPlatform ? agentPlatformAI : firebaseAI
                let model = ai.generativeModel(
                    modelName: candidate,
                    generationConfig: config,
                    systemInstruction: systemInstruction
                )
                return try await model.generateContent([ModelContent(role: "user", parts: [TextPart(promptText), pdfPart])])
            }
            response = result.result
            modelUsed = result.modelUsed
        } catch {
            guard useAgentPlatform, pdfData.count <= 19 * 1024 * 1024 else { throw error }
            logger.info("AgentPlatform PDF parse failed, falling back to inline googleAI: \(error.localizedDescription, privacy: .public)")
            useAgentPlatform = false
            let inlinePart = InlineDataPart(data: pdfData, mimeType: "application/pdf")
            let result = try await withModelFallback { candidate in
                let model = firebaseAI.generativeModel(
                    modelName: candidate,
                    generationConfig: config,
                    systemInstruction: systemInstruction
                )
                return try await model.generateContent([ModelContent(role: "user", parts: [TextPart(promptText), inlinePart])])
            }
            response = result.result
            modelUsed = result.modelUsed
        }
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

            let normalizedUnit = row.unit == "HCF_ccf" ? "HCF" : row.unit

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
            modelName: modelUsed,
            latencyMs: ms,
            costLabel: "~$0.01",
            fallbackReason: useAgentPlatform ? "Large PDF via Storage + Agent Platform" : nil,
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

        let prompt = "Reporting year: \(building.reportingYear)\n\n\(summaryJSON)"
        let (response, modelUsed) = try await withModelFallback { candidate in
            let model = firebaseAI.generativeModel(
                modelName: candidate,
                generationConfig: GenerationConfig(
                    maxOutputTokens: nil,
                    thinkingConfig: ThinkingConfig(thinkingLevel: .medium)
                ),
                systemInstruction: ModelContent(
                    role: "system",
                    parts: [TextPart(Prompts.dqcRemediationFallbackInstructions())]
                )
            )
            return try await model.generateContent(prompt)
        }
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
                modelName: modelUsed,
                latencyMs: ms,
                costLabel: "~$0.002",
                fallbackReason: "server template not provisioned; used in-repo prompt",
                upgradedFromLocal: false
            )
        )
    }

    // MARK: - 4. Hybrid Spatial Conditioned Area Classification (Gemini 4 + Metric Anchors)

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
        if let videoURL {
            if let vData = try? Data(contentsOf: videoURL), vData.count <= inlineLimitBytes {
                parts.append(InlineDataPart(data: vData, mimeType: "video/mp4"))
            } else {
                let frames = await extractFullHDKeyframes(from: videoURL, maxFrames: 8)
                for frame in frames {
                    parts.append(TextPart("Spatial zone frame at \(frame.timestamp):"))
                    parts.append(InlineDataPart(data: frame.jpeg, mimeType: "image/jpeg"))
                }
            }
        }
        for jpeg in snapshotJPEGs.prefix(4) {
            parts.append(InlineDataPart(data: jpeg, mimeType: "image/jpeg"))
        }

        let systemInstruction = ModelContent(
            role: "system",
            parts: [TextPart("""
            You are a commercial building energy engineer performing an LA EBEWE + ASHRAE Standard 211 spatial conditioning audit.
            Preserve the metric-anchored zone square footages provided from Apple RoomPlan LiDAR and parcel/CBC records (do not invent arbitrary total sq ft).
            Classify each zone's HVAC conditioning status (heated_and_cooled, heated_only, cooled_only, unconditioned, or enclosed_parking) using visual HVAC evidence from walkthrough media and equipment logs.
            Carve out enclosed parking from ESPM Building GFA per EPA Portfolio Manager rules.
            """)]
        )

        let (response, modelUsed) = try await withModelFallback { candidate in
            let model = firebaseAI.generativeModel(
                modelName: candidate,
                generationConfig: GenerationConfig(
                    maxOutputTokens: nil,
                    responseMIMEType: "application/json",
                    responseSchema: schema,
                    thinkingConfig: ThinkingConfig(thinkingLevel: .medium)
                ),
                systemInstruction: systemInstruction
            )
            return try await model.generateContent([ModelContent(role: "user", parts: parts)])
        }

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
            modelName: modelUsed,
            latencyMs: elapsedMs(since: start, clock: clock),
            costLabel: "Cloud",
            fallbackReason: "Multimodal HVAC conditioning classification anchored on LiDAR/CBC area.",
            upgradedFromLocal: true
        )
        return (zones.isEmpty ? building.spatialZones : zones, decoded.summaryNote, telemetry)
    }

    // MARK: - 5. Site Verification via Grounding with Google Maps

    static func verifySiteWithGoogleMaps(
        building: EBEWEBuilding
    ) async throws -> MapsVerificationResult {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let clock = ContinuousClock()
        let start = clock.now

        // Default to Wilshire Center / Los Angeles coordinates so Maps grounding is biased to LA.
        let laCoord = CLLocationCoordinate2D(latitude: 34.0618, longitude: -118.3004)
        let toolConfig = ToolConfig(
            retrievalConfig: RetrievalConfig(location: laCoord, languageCode: "en_US")
        )

        let prompt = """
        Verify the commercial property at \(building.address), Los Angeles, CA \(building.postalCode) (building name: \(building.buildingName), reported primary type: \(building.primaryType.displayName), CBC gross area: \(building.cbcGrossSqFt) sq ft).
        In 3 concise bullet points:
        1. Confirm the Google Maps place match, street address, and neighborhood in Los Angeles.
        2. Note visible property type / commercial tenants or garage/parking structure context that affects LA EBEWE Phase I & II (ESPM parking carve-out and LADWP / SoCalGas service territory).
        3. Flag any potential discrepancy against the reported primary use (\(building.primaryType.displayName)).
        Do not use em dashes or markdown asterisks.
        """

        let (response, modelUsed) = try await withModelFallback { candidate in
            let model = firebaseAI.generativeModel(
                modelName: candidate,
                generationConfig: GenerationConfig(
                    maxOutputTokens: nil,
                    thinkingConfig: ThinkingConfig(thinkingLevel: .low)
                ),
                tools: [.googleMaps()],
                toolConfig: toolConfig
            )
            return try await model.generateContent(prompt)
        }

        let summary = sanitizeMarkdownProse(response.text ?? "Google Maps verification returned no summary.")
        let chunks = response.candidates.first?.groundingMetadata?.groundingChunks ?? []
        let places: [MapsPlaceCitation] = chunks.compactMap { chunk in
            guard let maps = chunk.maps else { return nil }
            return MapsPlaceCitation(
                title: sanitizedMapsCitationTitle(maps.title, fallback: building.address),
                url: maps.url,
                placeID: maps.placeID
            )
        }

        let telemetry = InferenceTelemetry(
            taskName: "Google Maps Site Grounding",
            routingMode: .onlyInCloud,
            engine: .cloudGemini,
            modelName: modelUsed,
            latencyMs: elapsedMs(since: start, clock: clock),
            costLabel: "Cloud",
            fallbackReason: "Grounded via Google Maps (\(places.count) place citation\(places.count == 1 ? "" : "s")).",
            upgradedFromLocal: false
        )
        return MapsVerificationResult(summary: summary, places: places, telemetry: telemetry)
    }

    // MARK: - 6. Live Equipment Spec & LADWP/SoCalGas Rebate Lookup (Grounding with Google Search)

    static func lookupEquipmentSpecsAndRebates(
        equipment: EquipmentItem,
        building: EBEWEBuilding
    ) async throws -> EquipmentRebateLookupResult {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let clock = ContinuousClock()
        let start = clock.now

        let prompt = """
        You are an ASHRAE Level II commercial energy auditor working in Los Angeles (ZIP \(building.postalCode), LADWP electric & water territory, SoCalGas natural gas territory).
        Look up this field-captured equipment item using live Google Search:
        - Tag: \(equipment.tagName)
        - Category: \(equipment.category.displayName)
        - Manufacturer: \(equipment.manufacturer)
        - Model: \(equipment.modelNumber)
        - Capacity: \(equipment.capacityLabel)
        - Voltage/Phase: \(equipment.voltagePhase)
        - Fuel / Location: \(equipment.fuelType) in \(equipment.roomOrZone)
        - VFD installed: \(equipment.hasVFD ? "Yes" : "No")
        - Field flag: \(equipment.qualityFlag ?? "None")

        Return 3 concise bullets (no em dashes):
        1. Decoded nameplate specifications (nominal efficiency EER/IEER/AFUE, refrigerant type or motor class, and typical service life vs ASHRAE median).
        2. Current LADWP Custom Performance Program / Commercial Direct Install or SoCalGas Business Energy Efficiency rebate eligibility and typical incentive range.
        3. Recommended ASHRAE Level II ECM or Guideline 0.2 RCx action to verify on-site.
        """

        let (response, modelUsed) = try await withModelFallback { candidate in
            let model = firebaseAI.generativeModel(
                modelName: candidate,
                generationConfig: GenerationConfig(
                    maxOutputTokens: nil,
                    thinkingConfig: ThinkingConfig(thinkingLevel: .medium)
                ),
                tools: [.googleSearch()]
            )
            return try await model.generateContent(prompt)
        }

        let summary = sanitizeMarkdownProse(response.text ?? "No grounded spec/rebate summary returned.")
        let metadata = response.candidates.first?.groundingMetadata
        let chunks = metadata?.groundingChunks ?? []
        let searchEntryPointHTML = metadata?.searchEntryPoint?.renderedContent
        let sources: [WebSourceCitation] = chunks.compactMap { chunk in
            guard let web = chunk.web else { return nil }
            return WebSourceCitation(
                title: web.title ?? web.domain ?? "Web Source",
                url: web.uri.flatMap { URL(string: $0) },
                domain: web.domain
            )
        }

        let telemetry = InferenceTelemetry(
            taskName: "Equipment Spec & Rebate Search",
            routingMode: .onlyInCloud,
            engine: .cloudGemini,
            modelName: modelUsed,
            latencyMs: elapsedMs(since: start, clock: clock),
            costLabel: "Cloud",
            fallbackReason: "Grounded via Google Search (\(sources.count) live citation\(sources.count == 1 ? "" : "s")).",
            upgradedFromLocal: false
        )
        return EquipmentRebateLookupResult(
            summary: summary,
            sources: sources,
            searchEntryPointHTML: searchEntryPointHTML,
            telemetry: telemetry
        )
    }

    // MARK: - 7. ASHRAE Standard 211 ECM & Guideline 0.2 RCx Financial Synthesizer (High Thinking)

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
    ) async throws -> (measures: [ASHRAEConservationMeasure], thoughtSummary: String?, telemetry: InferenceTelemetry) {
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

        let systemInstruction = ModelContent(
            role: "system",
            parts: [TextPart("""
            You are a California Mechanical PE preparing an ASHRAE Standard 211 Level II Energy & Water Audit and ASHRAE Guideline 0.2 Retro-Commissioning measure schedule for LA EBEWE Phase II.
            Ground every measure in the building's real utility baseline, blended LADWP/SoCalGas tariffs, captured equipment inventory, water fixtures, and RCx observations.
            Return realistic savings, capex, simple payback (capex / annualCostSavingsUSD), MTCO2e reductions, and interactive effects notes. Do not use em dashes.
            """)]
        )

        let (response, modelUsed) = try await withModelFallback { candidate in
            let model = firebaseAI.generativeModel(
                modelName: candidate,
                generationConfig: GenerationConfig(
                    maxOutputTokens: nil,
                    responseMIMEType: "application/json",
                    responseSchema: schema,
                    thinkingConfig: ThinkingConfig(thinkingLevel: .high, includeThoughts: true)
                ),
                systemInstruction: systemInstruction
            )
            return try await model.generateContent([ModelContent(role: "user", parts: [TextPart(inputJSON)])])
        }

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

        let thoughtTokens = response.usageMetadata?.thoughtsTokenCount ?? 0
        let telemetry = InferenceTelemetry(
            taskName: "ASHRAE Level II ECM Synthesis",
            routingMode: .onlyInCloud,
            engine: .cloudGemini,
            modelName: modelUsed,
            latencyMs: elapsedMs(since: start, clock: clock),
            costLabel: "Cloud",
            fallbackReason: thoughtTokens > 0
                ? "ThinkingLevel.high (\(thoughtTokens) reasoning tokens) + PE interactive effects."
                : "ThinkingLevel.high ASHRAE Level II ECM & RCx synthesis.",
            upgradedFromLocal: false
        )
        return (
            measures.isEmpty ? ASHRAE211Engine.generateDeterministicMeasures(for: building, baseline: baseline) : measures,
            response.thoughtSummary,
            telemetry
        )
    }

    // MARK: - 8. Python-Verified ASHRAE Math Audit (Gemini Code Execution + High Thinking)

    static func verifyASHRAEMathWithPython(
        building: EBEWEBuilding,
        baseline: ASHRAE211BaselineReport,
        measures: [ASHRAEConservationMeasure]
    ) async throws -> PythonMathVerificationResult {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let clock = ContinuousClock()
        let start = clock.now

        let measureRows = measures.map { m in
            [
                "code": m.code,
                "title": m.title,
                "kwh_savings": Int(m.annualKWhSavings.rounded()),
                "therms_savings": Int(m.annualThermsSavings.rounded()),
                "water_gal_savings": Int(m.annualWaterGalSavings.rounded()),
                "cost_savings_usd": Int(m.annualCostSavingsUSD.rounded()),
                "capex_usd": Int(m.estimatedCapexUSD.rounded()),
                "reported_payback_yr": round(m.simplePaybackYears * 10) / 10,
            ] as [String: Any]
        }
        let payload: [String: Any] = [
            "building": building.buildingName,
            "espm_sqft": building.espmGrossSqFt,
            "annual_kwh": Int(baseline.annualElectricKWh.rounded()),
            "annual_therms": Int(baseline.annualGasTherms.rounded()),
            "annual_water_gal": Int(baseline.annualWaterGallons.rounded()),
            "blended_elec_usd_per_kwh": baseline.blendedElectricRatePerKWh,
            "blended_gas_usd_per_therm": baseline.blendedGasRatePerTherm,
            "reported_site_eui": baseline.siteEUI,
            "reported_reconciliation_pct": baseline.reconciliationPercent,
            "measures": measureRows,
        ]
        let jsonStr = (try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"

        let prompt = """
        Write and execute a short Python script using the code execution tool to independently verify this ASHRAE Standard 211 Level II audit package:
        1. Recompute Site EUI = (annual_kwh * 3.412 + annual_therms * 100.0) / espm_sqft and compare to reported_site_eui.
        2. Recompute total annual savings, total capex, blended simple payback (total_capex / total_savings), and 10-year NPV at a 6% discount rate.
        3. Check whether combined electric kWh savings exceed 45% of baseline (flag over-counting / interactive effects if so) and verify LA EBEWE GHG reduction (0.000285 MTCO2e/kWh LADWP + 0.0053 MTCO2e/therm SoCalGas).
        Print a clean verification table from Python, then give a concise 3-bullet PE sign-off summary. Do not use em dashes.

        Audit Data JSON:
        \(jsonStr)
        """

        let (response, modelUsed) = try await withModelFallback { candidate in
            let model = firebaseAI.generativeModel(
                modelName: candidate,
                generationConfig: GenerationConfig(
                    maxOutputTokens: nil,
                    thinkingConfig: ThinkingConfig(thinkingLevel: .high, includeThoughts: true)
                ),
                tools: [.codeExecution()]
            )
            return try await model.generateContent(prompt)
        }

        let allParts = response.candidates.first?.content.parts ?? []
        let executedCode = allParts
            .compactMap { ($0 as? ExecutableCodePart)?.code }
            .joined(separator: "\n\n")
        let executedOutput = allParts
            .compactMap { ($0 as? CodeExecutionResultPart)?.output }
            .joined(separator: "\n")

        let summary = response.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Python math verification completed."
        let telemetry = InferenceTelemetry(
            taskName: "Python ASHRAE Math Audit",
            routingMode: .onlyInCloud,
            engine: .cloudGemini,
            modelName: modelUsed,
            latencyMs: elapsedMs(since: start, clock: clock),
            costLabel: "Cloud",
            fallbackReason: executedCode.isEmpty
                ? "ThinkingLevel.high PE math verification."
                : "Verified via live Gemini Python sandbox (codeExecution).",
            upgradedFromLocal: false
        )

        return PythonMathVerificationResult(
            summary: summary,
            pythonCode: executedCode.isEmpty ? nil : executedCode,
            pythonOutput: executedOutput.isEmpty ? nil : executedOutput,
            thoughtSummary: response.thoughtSummary,
            telemetry: telemetry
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
        let equipment = building.equipmentInventory.map { eq in
            [
                "tag": eq.tagName,
                "category": eq.category.displayName,
                "manufacturer": eq.manufacturer,
                "model": eq.modelNumber,
                "capacity": eq.capacityLabel,
                "room": eq.roomOrZone,
                "vfd": eq.hasVFD,
                "qualityFlag": eq.qualityFlag ?? "",
            ] as [String: Any]
        }
        let water = building.waterFixtures.map { wf in
            [
                "kind": wf.kind.displayName,
                "qty": wf.quantity,
                "flow": "\(wf.flowRateValue) \(wf.flowRateUnit)",
                "room": wf.roomOrZone,
            ] as [String: Any]
        }
        let rcx = building.rcxFindings.map { r in
            [
                "title": r.title,
                "room": r.roomOrZone,
                "observation": r.observation,
            ] as [String: Any]
        }
        let payload: [String: Any] = [
            "buildingName": building.buildingName,
            "normalizedBuildingID": building.normalizedBuildingID,
            "primaryType": building.primaryType.rawValue,
            "cbcGrossSqFt": building.cbcGrossSqFt,
            "espmGrossSqFt": building.espmGrossSqFt,
            "onDeviceMeterScans": meters,
            "onDeviceEquipmentInventory": equipment,
            "onDeviceWaterFixtures": water,
            "onDeviceRCxFindings": rcx,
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

    // MARK: - Grounded Prose & Citation Sanitizers

    /// Converts Gemini Markdown prose (e.g. "* **Heading:** body") into clean plain-text bullets
    /// with zero literal asterisks, backticks, heading hashes, or em/en dashes.
    nonisolated static func sanitizeMarkdownProse(_ raw: String) -> String {
        let normalizedDashes = raw
            .replacingOccurrences(of: "\u{2014}", with: "-")
            .replacingOccurrences(of: "\u{2013}", with: "-")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let lines = normalizedDashes.components(separatedBy: "\n").map { rawLine -> String in
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { return "" }

            if let headingRange = line.range(of: #"^#{1,6}\s+"#, options: .regularExpression) {
                line.removeSubrange(headingRange)
            }

            if let bulletRange = line.range(of: #"^[\*\-\+]\s+"#, options: .regularExpression) {
                line.replaceSubrange(bulletRange, with: "\u{2022} ")
            }

            line = line
                .replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "__", with: "")
                .replacingOccurrences(of: "`", with: "")

            if let regex = try? NSRegularExpression(pattern: #"(?<!\w)\*([^\*\n]+?)\*(?!\w)"#) {
                let range = NSRange(line.startIndex..., in: line)
                line = regex.stringByReplacingMatches(in: line, range: range, withTemplate: "$1")
            }

            while line.hasPrefix("* ") {
                line = "\u{2022} " + line.dropFirst(2)
            }
            if line.hasPrefix("*") && !line.hasPrefix("* ") {
                line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
            }

            return line
        }

        var collapsed: [String] = []
        var lastWasBlank = false
        for line in lines {
            if line.isEmpty {
                if !lastWasBlank && !collapsed.isEmpty {
                    collapsed.append("")
                }
                lastWasBlank = true
            } else {
                collapsed.append(line)
                lastWasBlank = false
            }
        }
        return collapsed.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Strips leading bullet/dash artifacts from Google Maps grounding titles (e.g. "- Google Maps" -> "Google Maps").
    nonisolated static func sanitizedMapsCitationTitle(_ rawTitle: String?, fallback: String = "Google Maps") -> String {
        let trimSet = CharacterSet(charactersIn: "-*+\u{2022}\u{2013}\u{2014} \t\n\r")
        let candidate = (rawTitle ?? "")
            .trimmingCharacters(in: trimSet)
            .replacingOccurrences(of: "\u{2014}", with: "-")
            .replacingOccurrences(of: "\u{2013}", with: "-")
        if !candidate.isEmpty {
            return candidate
        }
        let cleanedFallback = fallback.trimmingCharacters(in: trimSet)
        return cleanedFallback.isEmpty ? "Google Maps" : cleanedFallback
    }

    /// Formats a Google Maps citation chip label without leading dashes or duplicated "(Google Maps)".
    nonisolated static func formattedMapsChipLabel(_ rawTitle: String) -> String {
        let cleaned = sanitizedMapsCitationTitle(rawTitle, fallback: "Google Maps")
        if cleaned.caseInsensitiveCompare("Google Maps") == .orderedSame {
            return "View on Google Maps"
        }
        if cleaned.localizedCaseInsensitiveContains("google maps") {
            return cleaned
        }
        return "\(cleaned) (Google Maps)"
    }
}
