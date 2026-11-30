import FirebaseAILogic
import FirebaseCore
import Foundation
import FoundationModels
import OSLog

/// Hybrid inference router through Firebase AI Logic and Apple Foundation Models.
@MainActor
enum HybridAI {
    static var cloudModelName: String {
        RemoteConfigService.shared.cloudModelName
    }

    static let fallbackCloudModelName = "gemini-4-hydrogen"

    static var firebaseAI: FirebaseAI {
        FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true)
    }

    // MARK: - LA EBEWE Phase I Generable Outputs & Results

    @available(iOS 27.0, *)
    @Generable(description: "Structured physical utility meter reading from basement OCR and location note.")
    struct GeneratedMeterScan {
        @Guide(description: "Provider code: LADWP_ELECTRIC, LADWP_WATER, SOCALGAS, or SOLAR_PV.")
        var providerCode: String

        @Guide(description: "Exact meter serial number (PM.../M... for LADWP electric, 8 digits for SoCalGas or water), or Unknown.")
        var meterSerialNumber: String

        @Guide(description: "Confidence percentage 0-100 based on OCR legibility.")
        var confidencePercent: Int

        @Guide(description: "True if serial is illegible, partial, or needs cloud image verification.")
        var needsCloudVerification: Bool

        @Guide(description: "Short note citing CT multiplier, compound dial, or vault location.")
        var auditNote: String
    }

    @available(iOS 27.0, *)
    @Generable(description: "EPA Portfolio Manager Property Use Details extracted from lobby decal OCR or walkthrough note.")
    struct GeneratedUseDetails {
        @Guide(description: "Total weekly operating hours (e.g. 70).")
        var weeklyOperatingHours: Double

        @Guide(description: "Estimated number of computers/workstations, or 0 if not mentioned.")
        var numberOfComputers: Int

        @Guide(description: "Workers on main shift, or 0 if not mentioned.")
        var workersOnMainShift: Int

        @Guide(description: "Percent of floor area cooled (0-100).")
        var percentCooled: Int

        @Guide(description: "Percent of floor area heated (0-100).")
        var percentHeated: Int

        @Guide(description: "Commercial refrigeration units observed, or 0.")
        var commercialRefrigerationUnits: Int

        @Guide(description: "Walk-in coolers/freezers observed, or 0.")
        var walkInCoolerCount: Int

        @Guide(description: "Vacant gross sq ft mentioned, or 0.")
        var vacantGrossSqFt: Int
    }

    struct MeterScanOutput: Sendable {
        let provider: MeterUtilityProvider
        let meterSerialNumber: String
        let ocrText: String
        let confidencePercent: Int
        let status: MeterCaptureStatus
        let telemetry: InferenceTelemetry
    }

    struct UseDetailsOutput: Sendable {
        let details: PropertyUseDetails
        let ocrText: String?
        let telemetry: InferenceTelemetry
    }

    private static let logger = Logger(subsystem: "co.wattwalk", category: "hybrid-ai")

    static var onDeviceUnavailableReason: String? {
        guard #available(iOS 27.0, *) else { return "needs iOS 27" }
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(.deviceNotEligible):
            return "device not eligible for Apple Intelligence"
        case .unavailable(.appleIntelligenceNotEnabled):
            return "Apple Intelligence is off"
        case .unavailable(.modelNotReady):
            return "on-device model still downloading"
        case .unavailable:
            return "on-device model unavailable"
        }
    }

    // MARK: - LA EBEWE Policy: Basement Meter Scan (PREFER_ON_DEVICE + Cloud Escalation)

    static func scanMeterPlate(
        imageData: Data,
        locationNote: String,
        isOnline: Bool
    ) async -> MeterScanOutput {
        let clock = ContinuousClock()
        let start = clock.now
        let ocr = await LocalOCR.recognizeText(in: imageData)
        let threshold = RemoteConfigService.shared.localConfidenceThreshold
        let instructions = Prompts.meterExtractionInstructions(
            variant: RemoteConfigService.shared.photoPromptVariant
        )
        let prompt = buildMeterPrompt(ocr: ocr, locationNote: locationNote)

        // 1. Try on-device Apple Foundation Models first when OCR fits the 4,096-token budget.
        if #available(iOS 27.0, *),
           onDeviceUnavailableReason == nil,
           ocr.count < 6_000
        {
            do {
                let session = LanguageModelSession(
                    model: SystemLanguageModel.default,
                    instructions: instructions
                )
                let response = try await session.respond(to: prompt, generating: GeneratedMeterScan.self)
                let gen = response.content
                let provider = parseProvider(gen.providerCode, ocr: ocr)
                let confidence = min(100, max(0, gen.confidencePercent))
                let serial = cleanSerial(gen.meterSerialNumber, fallbackOCR: ocr, provider: provider)

                if confidence >= threshold && !gen.needsCloudVerification && serial != "Unknown" {
                    let ms = elapsedMs(since: start, clock: clock)
                    return MeterScanOutput(
                        provider: provider,
                        meterSerialNumber: serial,
                        ocrText: ocr,
                        confidencePercent: confidence,
                        status: .done,
                        telemetry: InferenceTelemetry(
                            taskName: "Meter Plate Scan",
                            routingMode: .preferOnDevice,
                            engine: .appleFoundationModels,
                            modelName: "SystemLanguageModel",
                            latencyMs: ms,
                            costLabel: "$0",
                            fallbackReason: nil,
                            upgradedFromLocal: false
                        )
                    )
                }

                // Low confidence or flagged for cloud verification.
                if isOnline && FirebaseApp.app() != nil {
                    if let cloudResult = try? await cloudScanMeterPlate(
                        imageData: imageData,
                        ocr: ocr,
                        locationNote: locationNote,
                        start: start,
                        clock: clock,
                        upgradedFromLocal: true,
                        fallbackReason: "local confidence \(confidence)% < \(threshold)%"
                    ) {
                        return cloudResult
                    }
                }

                let ms = elapsedMs(since: start, clock: clock)
                return MeterScanOutput(
                    provider: provider,
                    meterSerialNumber: serial,
                    ocrText: ocr,
                    confidencePercent: confidence,
                    status: .queuedForCloud,
                    telemetry: InferenceTelemetry(
                        taskName: "Meter Plate Scan",
                        routingMode: .preferOnDevice,
                        engine: .queuedOffline,
                        modelName: "SystemLanguageModel (Queued)",
                        latencyMs: ms,
                        costLabel: "$0",
                        fallbackReason: isOnline ? "cloud escalation deferred" : "offline in basement; queued for Wi-Fi verification",
                        upgradedFromLocal: false
                    )
                )
            } catch {
                logger.info("On-device meter scan failed: \(String(describing: error), privacy: .public)")
            }
        }

        // 2. If local Apple FM is unavailable and we are online, escalate via Firebase AI Logic LanguageModelSession.
        if isOnline && FirebaseApp.app() != nil {
            let reason = onDeviceUnavailableReason ?? "on-device model failed"
            if let cloudResult = try? await cloudScanMeterPlate(
                imageData: imageData,
                ocr: ocr,
                locationNote: locationNote,
                start: start,
                clock: clock,
                upgradedFromLocal: false,
                fallbackReason: reason
            ) {
                return cloudResult
            }
        }

        // 3. Deterministic Vision + Regex fallback (works offline or on Simulator without Apple FM).
        let heuristic = heuristicMeterFromOCR(ocr: ocr, locationNote: locationNote)
        let ms = elapsedMs(since: start, clock: clock)
        let offlineReason = isOnline
            ? (onDeviceUnavailableReason ?? "Firebase not configured")
            : "offline; Vision + Regex first pass queued for cloud"
        return MeterScanOutput(
            provider: heuristic.provider,
            meterSerialNumber: heuristic.serial,
            ocrText: ocr,
            confidencePercent: heuristic.confidence,
            status: isOnline ? .done : .queuedForCloud,
            telemetry: InferenceTelemetry(
                taskName: "Meter Plate Scan",
                routingMode: .preferOnDevice,
                engine: isOnline ? .localVisionAndRules : .queuedOffline,
                modelName: "Vision OCR + Regex",
                latencyMs: ms,
                costLabel: "$0",
                fallbackReason: offlineReason,
                upgradedFromLocal: false
            )
        )
    }

    private struct CloudMeterVisionPayload: Decodable {
        let providerCode: String
        let meterSerialNumber: String
        let confidencePercent: Int
        let needsCloudVerification: Bool?
        let auditNote: String?
    }

    @available(iOS 27.0, *)
    private static func cloudScanMeterPlate(
        imageData: Data,
        ocr: String,
        locationNote: String,
        start: ContinuousClock.Instant,
        clock: ContinuousClock,
        upgradedFromLocal: Bool,
        fallbackReason: String?
    ) async throws -> MeterScanOutput {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let instructions = Prompts.meterExtractionInstructions(
            variant: RemoteConfigService.shared.photoPromptVariant
        )
        let meterSchema = Schema.object(
            properties: [
                "providerCode": .enumeration(
                    values: ["LADWP_ELECTRIC", "LADWP_WATER", "SOCALGAS", "SOLAR_PV"],
                    description: "Utility provider read visually from the nameplate."
                ),
                "meterSerialNumber": .string(description: "Exact meter serial number visible on the plate, or Unknown."),
                "confidencePercent": .integer(description: "Visual reading confidence from 0 to 100."),
                "needsCloudVerification": .boolean(description: "True only if plate remains illegible.", nullable: true),
                "auditNote": .string(description: "Short note citing CT multiplier, compound dial, or vault markings.", nullable: true),
            ],
            optionalProperties: ["needsCloudVerification", "auditNote"]
        )

        let roiCropJPEG = await LocalOCR.croppedTextRegionJPEG(from: imageData)
        let prompt = """
        Inspect the attached meter nameplate image (and zoomed text-region crop when present) directly with vision.
        Correct any OCR misreads on scratched, glared, or angled digits and capture CT multipliers or compound water dials.
        \(buildMeterPrompt(ocr: ocr, locationNote: locationNote))
        """

        var parts: [any Part] = [
            InlineDataPart(data: imageData, mimeType: "image/jpeg"),
        ]
        if let roiCropJPEG {
            parts.append(InlineDataPart(data: roiCropJPEG, mimeType: "image/jpeg"))
        }
        parts.append(TextPart(prompt))

        let candidates = cloudModelName == fallbackCloudModelName
            ? [cloudModelName]
            : [cloudModelName, fallbackCloudModelName]

        var lastError: Error = HybridAIError.invalidCloudResponse
        for candidateModel in candidates {
            do {
                let model = firebaseAI.generativeModel(
                    modelName: candidateModel,
                    generationConfig: GenerationConfig(
                        maxOutputTokens: nil,
                        responseMIMEType: "application/json",
                        responseSchema: meterSchema,
                        thinkingConfig: ThinkingConfig(thinkingLevel: .medium)
                    ),
                    systemInstruction: ModelContent(role: "system", parts: [TextPart(instructions)])
                )
                let response = try await model.generateContent([ModelContent(role: "user", parts: parts)])
                guard let text = response.text, let data = text.data(using: .utf8) else {
                    throw HybridAIError.invalidCloudResponse
                }
                let decoded = try JSONDecoder().decode(CloudMeterVisionPayload.self, from: data)
                let provider = parseProvider(decoded.providerCode, ocr: ocr)
                let serial = cleanSerial(decoded.meterSerialNumber, fallbackOCR: ocr, provider: provider)
                let ms = elapsedMs(since: start, clock: clock)
                let cropTag = roiCropJPEG != nil ? "full plate + ROI crop" : "full plate"
                let combinedReason = [fallbackReason, "multimodal vision (\(cropTag))"]
                    .compactMap { $0 }
                    .joined(separator: " | ")

                return MeterScanOutput(
                    provider: provider,
                    meterSerialNumber: serial,
                    ocrText: ocr,
                    confidencePercent: min(100, max(0, decoded.confidencePercent)),
                    status: .done,
                    telemetry: InferenceTelemetry(
                        taskName: "Meter Plate Vision Scan",
                        routingMode: .preferOnDevice,
                        engine: .cloudGemini,
                        modelName: candidateModel,
                        latencyMs: ms,
                        costLabel: "~$0.002",
                        fallbackReason: combinedReason,
                        upgradedFromLocal: upgradedFromLocal
                    )
                )
            } catch {
                lastError = error
                logger.info("Cloud meter vision failed on \(candidateModel, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        throw lastError
    }

    // MARK: - LA EBEWE Policy: Lobby Hours & Property Use Details (PREFER_ON_DEVICE)

    static func extractWalkthroughUseDetails(
        note: String,
        lobbyPhotoData: Data?,
        propertyType: PrimaryPropertyType,
        isOnline: Bool
    ) async -> UseDetailsOutput {
        let clock = ContinuousClock()
        let start = clock.now

        var ocrText: String?
        if let lobbyPhotoData {
            let recognized = await LocalOCR.recognizeText(in: lobbyPhotoData)
            if !recognized.isEmpty {
                ocrText = recognized
            }
        }

        let instructions = Prompts.useDetailsExtractionInstructions(
            variant: RemoteConfigService.shared.notePromptVariant
        )
        let prompt = """
        Property type: \(propertyType.displayName)
        Lobby OCR text:
        \(ocrText ?? "(none)")
        Walkthrough note:
        \(note.isEmpty ? "(none)" : note)
        """

        if #available(iOS 27.0, *), onDeviceUnavailableReason == nil {
            do {
                let session = LanguageModelSession(
                    model: SystemLanguageModel.default,
                    instructions: instructions
                )
                let response = try await session.respond(to: prompt, generating: GeneratedUseDetails.self)
                let details = mapGeneratedUseDetails(response.content, note: note)
                let ms = elapsedMs(since: start, clock: clock)
                return UseDetailsOutput(
                    details: details,
                    ocrText: ocrText,
                    telemetry: InferenceTelemetry(
                        taskName: "Lobby & Use Details",
                        routingMode: .preferOnDevice,
                        engine: .appleFoundationModels,
                        modelName: "SystemLanguageModel",
                        latencyMs: ms,
                        costLabel: "$0",
                        fallbackReason: nil,
                        upgradedFromLocal: false
                    )
                )
            } catch {
                logger.info("On-device use details extraction failed: \(String(describing: error), privacy: .public)")
            }
        }

        if #available(iOS 27.0, *), isOnline, FirebaseApp.app() != nil {
            let reason = onDeviceUnavailableReason ?? "on-device model failed"
            let candidates = cloudModelName == fallbackCloudModelName
                ? [cloudModelName]
                : [cloudModelName, fallbackCloudModelName]
            for candidateModel in candidates {
                do {
                    let model = firebaseAI.geminiLanguageModel(name: candidateModel)
                    let session = LanguageModelSession(model: model, instructions: instructions)
                    let response = try await session.respond(to: prompt, generating: GeneratedUseDetails.self)
                    let details = mapGeneratedUseDetails(response.content, note: note)
                    let ms = elapsedMs(since: start, clock: clock)
                    return UseDetailsOutput(
                        details: details,
                        ocrText: ocrText,
                        telemetry: InferenceTelemetry(
                            taskName: "Lobby & Use Details",
                            routingMode: .preferOnDevice,
                            engine: .cloudGemini,
                            modelName: candidateModel,
                            latencyMs: ms,
                            costLabel: "~$0.001",
                            fallbackReason: reason,
                            upgradedFromLocal: false
                        )
                    )
                } catch {
                    logger.info("Cloud use details extraction failed on \(candidateModel, privacy: .public): \(String(describing: error), privacy: .public)")
                }
            }
        }

        let fallbackDetails = heuristicUseDetails(ocr: ocrText ?? "", note: note)
        let ms = elapsedMs(since: start, clock: clock)
        return UseDetailsOutput(
            details: fallbackDetails,
            ocrText: ocrText,
            telemetry: InferenceTelemetry(
                taskName: "Lobby & Use Details",
                routingMode: .preferOnDevice,
                engine: .localVisionAndRules,
                modelName: "Vision OCR + Rules",
                latencyMs: ms,
                costLabel: "$0",
                fallbackReason: isOnline ? (onDeviceUnavailableReason ?? "cloud fallback unavailable") : "offline; local rules applied",
                upgradedFromLocal: false
            )
        )
    }

    // MARK: - Helpers

    private static func buildMeterPrompt(ocr: String, locationNote: String) -> String {
        """
        Location note: \(locationNote.isEmpty ? "Basement mechanical/meter room" : locationNote)
        Nameplate OCR text:
        \(ocr.isEmpty ? "(no OCR text)" : ocr)
        """
    }

    private static func parseProvider(_ code: String, ocr: String) -> MeterUtilityProvider {
        let upper = code.uppercased()
        if upper.contains("WATER") || ocr.uppercased().contains("WATER") || ocr.uppercased().contains("HCF") {
            return .ladwpWater
        }
        if upper.contains("GAS") || ocr.uppercased().contains("SOCALGAS") || ocr.uppercased().contains("THERM") {
            return .socalGas
        }
        if upper.contains("SOLAR") {
            return .solarPV
        }
        return .ladwpElectric
    }

    private static func cleanSerial(
        _ candidate: String,
        fallbackOCR: String,
        provider: MeterUtilityProvider
    ) -> String {
        let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, trimmed.lowercased() != "unknown" {
            if provider == .socalGas, let eightDigits = firstMatch(in: trimmed, pattern: #"\b\d{8}\b"#) {
                return eightDigits
            }
            return trimmed
        }
        return heuristicMeterFromOCR(ocr: fallbackOCR, locationNote: "").serial
    }

    private static func heuristicMeterFromOCR(
        ocr: String,
        locationNote: String
    ) -> (provider: MeterUtilityProvider, serial: String, confidence: Int) {
        let combined = "\(ocr)\n\(locationNote)".uppercased()
        if let ladwpElectric = firstMatch(in: combined, pattern: #"\b(?:PM|M)\d{4,6}-\d{6,10}\b"#) {
            return (.ladwpElectric, ladwpElectric, 88)
        }
        if combined.contains("SOCALGAS") || combined.contains("NATURAL GAS") || combined.contains("THERM") {
            let serial = firstMatch(in: combined, pattern: #"\b\d{8}\b"#) ?? "Unknown"
            return (.socalGas, serial, serial == "Unknown" ? 45 : 86)
        }
        if combined.contains("WATER") || combined.contains("HCF") || combined.contains("COMPOUND") {
            let serial = firstMatch(in: combined, pattern: #"\b\d{8}\b"#) ?? "Unknown"
            return (.ladwpWater, serial, serial == "Unknown" ? 45 : 85)
        }
        if let eightDigit = firstMatch(in: combined, pattern: #"\b\d{8}\b"#) {
            return (.socalGas, eightDigit, 75)
        }
        return (.ladwpElectric, "Unknown", 40)
    }

    private static func firstMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let swiftRange = Range(match.range, in: text)
        else { return nil }
        return String(text[swiftRange])
    }

    @available(iOS 27.0, *)
    private static func mapGeneratedUseDetails(_ gen: GeneratedUseDetails, note: String) -> PropertyUseDetails {
        var details = PropertyUseDetails()
        details.weeklyOperatingHours = gen.weeklyOperatingHours > 0 ? gen.weeklyOperatingHours : 65
        details.numberOfComputers = max(0, gen.numberOfComputers)
        details.workersOnMainShift = max(0, gen.workersOnMainShift)
        details.percentCooled = min(100, max(0, gen.percentCooled))
        details.percentHeated = min(100, max(0, gen.percentHeated))
        details.commercialRefrigerationUnits = max(0, gen.commercialRefrigerationUnits)
        details.walkInCoolerCount = max(0, gen.walkInCoolerCount)
        details.vacantGrossSqFt = max(0, gen.vacantGrossSqFt)
        details.walkthroughNote = note
        details.confirmedByUser = true
        return details
    }

    private static func heuristicUseDetails(ocr: String, note: String) -> PropertyUseDetails {
        let combined = "\(ocr)\n\(note)".uppercased()
        var details = PropertyUseDetails()
        if combined.contains("7:00 AM - 8:00 PM") && combined.contains("8:00 AM - 1:00 PM") {
            details.weeklyOperatingHours = 70
        } else if combined.contains("MON-FRI") {
            details.weeklyOperatingHours = 65
        }
        details.walkthroughNote = note
        details.confirmedByUser = true
        return details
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

enum HybridAIError: Error, Equatable, LocalizedError {
    case unsupportedOS
    case firebaseNotConfigured
    case onDeviceUnavailable(String)
    case invalidCloudResponse

    var errorDescription: String? {
        switch self {
        case .unsupportedOS:
            return "Requires iOS 27 or later."
        case .firebaseNotConfigured:
            return "Firebase is not configured (missing GoogleService-Info.plist)."
        case .onDeviceUnavailable(let reason):
            return "On-device model unavailable: \(reason)."
        case .invalidCloudResponse:
            return "Cloud model returned an empty or unreadable response."
        }
    }
}
