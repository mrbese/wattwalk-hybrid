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

    // MARK: - Legacy Types (Removed in Task 6 once legacy views are deleted)

    enum Source: String, Codable, Equatable, Sendable {
        case onDevice = "on_device"
        case cloud
    }

    enum Mode: Sendable {
        case preferOnDevice
        case onDeviceOnly
        case cloudOnly
    }

    struct Reply: Sendable {
        let text: String
        let source: Source
        let fallbackReason: String?
    }

    struct StructuredEquipmentResult: Sendable {
        let fields: EquipmentFields
        let ocrText: String?
        let source: Source
        let fallbackReason: String?
        let needsCloudUpgrade: Bool
    }

    @available(iOS 27.0, *)
    @Generable(description: "Structured commercial HVAC, lighting, or electrical equipment record.")
    struct GeneratedEquipmentFields {
        @Guide(description: "Equipment type, such as Rooftop Unit, Air Handler, Chiller, Boiler, Split System, Water Heater, or Lighting Panel.")
        var type: String

        @Guide(description: "Manufacturer name, or Unknown if not stated.")
        var make: String

        @Guide(description: "Model number, or Unknown if not stated.")
        var model: String

        @Guide(description: "Capacity or size with units (tons, kW, BTU/hr, HP, CFM, or amps), or Unknown.")
        var size: String

        @Guide(description: "Physical condition: Good, Fair, Poor, or Unknown.")
        var condition: String

        @Guide(description: "One short sentence noting any energy audit check worth making.")
        var auditNote: String

        var asEquipmentFields: EquipmentFields {
            EquipmentFields(
                type: type,
                make: make,
                model: model,
                size: size,
                condition: condition,
                auditNote: auditNote
            )
        }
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
        let model = firebaseAI.geminiLanguageModel(name: cloudModelName)
        let session = LanguageModelSession(model: model, instructions: instructions)
        let prompt = buildMeterPrompt(ocr: ocr, locationNote: locationNote)
        let response = try await session.respond(to: prompt, generating: GeneratedMeterScan.self)
        let gen = response.content
        let provider = parseProvider(gen.providerCode, ocr: ocr)
        let serial = cleanSerial(gen.meterSerialNumber, fallbackOCR: ocr, provider: provider)
        let ms = elapsedMs(since: start, clock: clock)

        return MeterScanOutput(
            provider: provider,
            meterSerialNumber: serial,
            ocrText: ocr,
            confidencePercent: min(100, max(0, gen.confidencePercent)),
            status: .done,
            telemetry: InferenceTelemetry(
                taskName: "Meter Plate Scan",
                routingMode: .preferOnDevice,
                engine: .cloudGemini,
                modelName: cloudModelName,
                latencyMs: ms,
                costLabel: "~$0.001",
                fallbackReason: fallbackReason,
                upgradedFromLocal: upgradedFromLocal
            )
        )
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
            do {
                let model = firebaseAI.geminiLanguageModel(name: cloudModelName)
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
                        modelName: cloudModelName,
                        latencyMs: ms,
                        costLabel: "~$0.001",
                        fallbackReason: reason,
                        upgradedFromLocal: false
                    )
                )
            } catch {
                logger.info("Cloud use details extraction failed: \(String(describing: error), privacy: .public)")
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

    // MARK: - Legacy APIs (Removed in Task 6 once legacy views are deleted)

    static func respond(
        to prompt: String,
        instructions: String,
        mode: Mode = .preferOnDevice
    ) async throws -> Reply {
        guard #available(iOS 27.0, *) else { throw HybridAIError.unsupportedOS }

        switch mode {
        case .cloudOnly:
            return try await cloudText(prompt, instructions: instructions, fallbackReason: nil)
        case .onDeviceOnly:
            if let reason = onDeviceUnavailableReason {
                throw HybridAIError.onDeviceUnavailable(reason)
            }
            return try await onDeviceText(prompt, instructions: instructions)
        case .preferOnDevice:
            if let reason = onDeviceUnavailableReason {
                return try await cloudText(prompt, instructions: instructions, fallbackReason: reason)
            }
            do {
                return try await onDeviceText(prompt, instructions: instructions)
            } catch {
                logger.info(
                    "On-device model failed, using cloud: \(String(describing: error), privacy: .public)"
                )
                return try await cloudText(
                    prompt, instructions: instructions, fallbackReason: "on-device model failed"
                )
            }
        }
    }

    static func extractFromNote(
        note: String,
        ocrText: String? = nil,
        forceOffline: Bool = false
    ) async throws -> StructuredEquipmentResult {
        guard #available(iOS 27.0, *) else { throw HybridAIError.unsupportedOS }

        let instructions = Prompts.noteExtractionInstructions(
            variant: RemoteConfigService.shared.notePromptVariant
        )
        let prompt = buildNotePrompt(note: note, ocrText: ocrText)

        if let reason = onDeviceUnavailableReason {
            if forceOffline {
                throw HybridAIError.onDeviceUnavailable(reason)
            }
            let fields = try await cloudStructuredNote(prompt: prompt, instructions: instructions)
            return StructuredEquipmentResult(
                fields: fields,
                ocrText: ocrText,
                source: .cloud,
                fallbackReason: reason,
                needsCloudUpgrade: false
            )
        }

        do {
            let fields = try await onDeviceStructuredNote(prompt: prompt, instructions: instructions)
            return StructuredEquipmentResult(
                fields: fields,
                ocrText: ocrText,
                source: .onDevice,
                fallbackReason: nil,
                needsCloudUpgrade: false
            )
        } catch {
            if forceOffline {
                throw error
            }
            logger.info(
                "On-device note extraction failed, using cloud: \(String(describing: error), privacy: .public)"
            )
            let fields = try await cloudStructuredNote(prompt: prompt, instructions: instructions)
            return StructuredEquipmentResult(
                fields: fields,
                ocrText: ocrText,
                source: .cloud,
                fallbackReason: "on-device model failed",
                needsCloudUpgrade: false
            )
        }
    }

    static func extractFromPhoto(
        imageData: Data,
        note: String,
        isOnline: Bool
    ) async throws -> StructuredEquipmentResult {
        guard #available(iOS 27.0, *) else { throw HybridAIError.unsupportedOS }

        if isOnline && FirebaseApp.app() != nil {
            do {
                let fields = try await cloudPhotoExtraction(imageData: imageData, note: note)
                return StructuredEquipmentResult(
                    fields: fields,
                    ocrText: nil,
                    source: .cloud,
                    fallbackReason: nil,
                    needsCloudUpgrade: false
                )
            } catch {
                logger.info(
                    "Cloud photo extraction failed, falling back to on-device OCR: \(String(describing: error), privacy: .public)"
                )
                return try await onDevicePhotoFallback(
                    imageData: imageData,
                    note: note,
                    fallbackReason: "cloud request failed"
                )
            }
        } else {
            let reason = isOnline ? "Firebase not configured" : "offline"
            return try await onDevicePhotoFallback(
                imageData: imageData,
                note: note,
                fallbackReason: reason
            )
        }
    }

    static func upgradeQueuedPhoto(
        imageData: Data,
        note: String
    ) async throws -> EquipmentFields {
        try await cloudPhotoExtraction(imageData: imageData, note: note)
    }

    static func summarizeWalk(_ walk: BuildingWalk, forceOffline: Bool = false) async throws -> Reply {
        let instructions = Prompts.walkSummaryInstructions(
            variant: RemoteConfigService.shared.summaryPromptVariant
        )
        let lines = walk.items.enumerated().map { index, item in
            "\(index + 1). \(item.fields.type) | \(item.fields.make) \(item.fields.model) | \(item.fields.size) | condition: \(item.fields.condition) | note: \(item.auditorNote)"
        }.joined(separator: "\n")

        let prompt = """
        Building: \(walk.buildingName)
        Captured equipment (\(walk.items.count) items):
        \(lines)
        """

        return try await respond(
            to: prompt,
            instructions: instructions,
            mode: forceOffline ? .onDeviceOnly : .preferOnDevice
        )
    }

    private static func buildNotePrompt(note: String, ocrText: String?) -> String {
        var parts: [String] = []
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedNote.isEmpty {
            parts.append("Auditor note: \(trimmedNote)")
        }
        if let ocrText, !ocrText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append("Nameplate OCR text:\n\(ocrText)")
        }
        if parts.isEmpty {
            parts.append("Auditor note: Unlabeled commercial building equipment.")
        }
        return parts.joined(separator: "\n\n")
    }

    @available(iOS 27.0, *)
    private static func onDevicePhotoFallback(
        imageData: Data,
        note: String,
        fallbackReason: String
    ) async throws -> StructuredEquipmentResult {
        let ocr = await LocalOCR.recognizeText(in: imageData)
        let instructions = Prompts.noteExtractionInstructions(
            variant: RemoteConfigService.shared.notePromptVariant
        )
        let prompt = buildNotePrompt(note: note, ocrText: ocr)

        if let unavailable = onDeviceUnavailableReason {
            let fields = heuristicFieldsFromOCR(ocr: ocr, note: note)
            return StructuredEquipmentResult(
                fields: fields,
                ocrText: ocr.isEmpty ? nil : ocr,
                source: .onDevice,
                fallbackReason: "\(fallbackReason); \(unavailable)",
                needsCloudUpgrade: true
            )
        }

        do {
            let fields = try await onDeviceStructuredNote(prompt: prompt, instructions: instructions)
            return StructuredEquipmentResult(
                fields: fields,
                ocrText: ocr.isEmpty ? nil : ocr,
                source: .onDevice,
                fallbackReason: fallbackReason,
                needsCloudUpgrade: true
            )
        } catch {
            let fields = heuristicFieldsFromOCR(ocr: ocr, note: note)
            return StructuredEquipmentResult(
                fields: fields,
                ocrText: ocr.isEmpty ? nil : ocr,
                source: .onDevice,
                fallbackReason: "\(fallbackReason); on-device model failed",
                needsCloudUpgrade: true
            )
        }
    }

    private static func heuristicFieldsFromOCR(ocr: String, note: String) -> EquipmentFields {
        let preview = ocr
            .split(separator: "\n")
            .prefix(2)
            .joined(separator: " ")
        return EquipmentFields(
            type: note.isEmpty ? "Equipment" : note,
            make: "Unknown",
            model: "Unknown",
            size: "Unknown",
            condition: "Unknown",
            auditNote: preview.isEmpty ? "Queued for cloud nameplate reading." : "OCR preview: \(preview)"
        )
    }

    @available(iOS 27.0, *)
    private static func onDeviceText(_ prompt: String, instructions: String) async throws -> Reply {
        let session = LanguageModelSession(
            model: SystemLanguageModel.default, instructions: instructions
        )
        let response = try await session.respond(to: prompt)
        return Reply(text: response.content, source: .onDevice, fallbackReason: nil)
    }

    @available(iOS 27.0, *)
    private static func cloudText(
        _ prompt: String, instructions: String, fallbackReason: String?
    ) async throws -> Reply {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let model = firebaseAI.geminiLanguageModel(name: cloudModelName)
        let session = LanguageModelSession(model: model, instructions: instructions)
        let response = try await session.respond(to: prompt)
        return Reply(text: response.content, source: .cloud, fallbackReason: fallbackReason)
    }

    @available(iOS 27.0, *)
    private static func onDeviceStructuredNote(
        prompt: String, instructions: String
    ) async throws -> EquipmentFields {
        let session = LanguageModelSession(
            model: SystemLanguageModel.default, instructions: instructions
        )
        let response = try await session.respond(
            to: prompt, generating: GeneratedEquipmentFields.self
        )
        return response.content.asEquipmentFields
    }

    @available(iOS 27.0, *)
    private static func cloudStructuredNote(
        prompt: String, instructions: String
    ) async throws -> EquipmentFields {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let model = firebaseAI.geminiLanguageModel(name: cloudModelName)
        let session = LanguageModelSession(model: model, instructions: instructions)
        let response = try await session.respond(
            to: prompt, generating: GeneratedEquipmentFields.self
        )
        return response.content.asEquipmentFields
    }

    private static func cloudPhotoExtraction(
        imageData: Data,
        note: String
    ) async throws -> EquipmentFields {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let schema = Schema.object(
            properties: [
                "type": .string(description: "Equipment type such as Rooftop Unit, Chiller, Boiler, Air Handler, Split System, Water Heater, or Lighting Panel."),
                "make": .string(description: "Manufacturer name, or Unknown if illegible."),
                "model": .string(description: "Model number from nameplate, or Unknown if illegible."),
                "size": .string(description: "Capacity or size with units (tons, kW, BTU/hr, HP, CFM, or voltage/amps), or Unknown."),
                "condition": .string(description: "Physical condition: Good, Fair, Poor, or Unknown."),
                "auditNote": .string(description: "One short sentence noting any energy audit check worth making."),
            ]
        )
        let config = GenerationConfig(
            responseMIMEType: "application/json",
            responseSchema: schema
        )
        let instructions = Prompts.photoExtractionInstructions(
            variant: RemoteConfigService.shared.photoPromptVariant
        )
        let model = firebaseAI.generativeModel(
            modelName: cloudModelName,
            generationConfig: config,
            systemInstruction: ModelContent(role: "system", parts: [TextPart(instructions)])
        )
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let promptText = trimmedNote.isEmpty
            ? "Read this equipment nameplate and extract the fields."
            : "Auditor note: \(trimmedNote)\nRead this equipment nameplate and extract the fields."
        let response = try await model.generateContent(
            promptText,
            InlineDataPart(data: imageData, mimeType: "image/jpeg")
        )
        guard let text = response.text, let data = text.data(using: .utf8) else {
            throw HybridAIError.invalidCloudResponse
        }
        return try JSONDecoder().decode(EquipmentFields.self, from: data)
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
