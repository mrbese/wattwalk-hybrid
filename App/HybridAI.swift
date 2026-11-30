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

    @available(iOS 27.0, *)
    @Generable(description: "Structured HVAC, motor, DHW, or electrical nameplate fields from on-device OCR.")
    struct GeneratedEquipmentPlate {
        @Guide(description: "Category: rooftop_unit, chiller, boiler, split_system_heat_pump, water_heater, fan_pump_motor, lighting_fixture, bms_controls, or electrical_panel.")
        var categoryCode: String

        @Guide(description: "Short equipment tag like CH-2, RTU-3, B-1, or P-1.")
        var tagName: String

        @Guide(description: "Manufacturer name, or Verify on nameplate.")
        var manufacturer: String

        @Guide(description: "Exact model number visible in OCR, or Verify on nameplate.")
        var modelNumber: String

        @Guide(description: "Exact serial number visible in OCR, or Verify on nameplate.")
        var serialNumber: String

        @Guide(description: "Capacity label like 150 Tons Centrifugal or 20 Tons Packaged.")
        var capacityLabel: String

        @Guide(description: "Fuel type: Electric, Natural Gas, or Electric / Gas.")
        var fuelType: String

        @Guide(description: "Electrical service like 460V 3-Phase or Verify voltage.")
        var voltagePhase: String

        @Guide(description: "Estimated rated input kW.")
        var ratedKW: Double

        @Guide(description: "True if Variable Frequency Drive (VFD) is indicated.")
        var hasVFD: Bool

        @Guide(description: "OCR legibility confidence 0 to 100.")
        var confidencePercent: Int

        @Guide(description: "Empty string if clear, or short reason if glare or blur obscures fields.")
        var glareFlag: String
    }

    struct EquipmentPlateScanOutput: Sendable {
        let item: EquipmentItem
        let ocrText: String
        let confidencePercent: Int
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
        isOnline: Bool,
        forceCloudUpgrade: Bool = false
    ) async -> MeterScanOutput {
        let clock = ContinuousClock()
        let start = clock.now
        let ocr = await LocalOCR.recognizeText(in: imageData)
        let threshold = RemoteConfigService.shared.localConfidenceThreshold
        let instructions = Prompts.meterExtractionInstructions(
            variant: RemoteConfigService.shared.photoPromptVariant
        )
        let prompt = buildMeterPrompt(ocr: ocr, locationNote: locationNote)

        var cloudAttemptError: String?
        if forceCloudUpgrade && isOnline && FirebaseApp.app() != nil {
            do {
                return try await cloudScanMeterPlate(
                    imageData: imageData,
                    ocr: ocr,
                    locationNote: locationNote,
                    start: start,
                    clock: clock,
                    upgradedFromLocal: true,
                    fallbackReason: "Wi-Fi reconnected; cloud vision upgrade"
                )
            } catch {
                cloudAttemptError = "cloud upgrade retry needed (\(error.localizedDescription))"
            }
        }

        // 1. Try on-device Apple Foundation Models first when OCR fits the 4,096-token budget.
        if !forceCloudUpgrade,
           #available(iOS 27.0, *),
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

        // 2. If local Apple FM is unavailable and we are online, escalate via Firebase AI Logic.
        // Skip when forceCloudUpgrade already attempted and failed to avoid duplicate cloud retries.
        if !forceCloudUpgrade, isOnline, FirebaseApp.app() != nil {
            let reason = onDeviceUnavailableReason ?? "on-device model failed"
            do {
                return try await cloudScanMeterPlate(
                    imageData: imageData,
                    ocr: ocr,
                    locationNote: locationNote,
                    start: start,
                    clock: clock,
                    upgradedFromLocal: false,
                    fallbackReason: reason
                )
            } catch {
                cloudAttemptError = "cloud escalation deferred (\(error.localizedDescription))"
            }
        }

        // 3. Deterministic Vision + Regex fallback (works offline or on Simulator without Apple FM).
        let heuristic = heuristicMeterFromOCR(ocr: ocr, locationNote: locationNote)
        let ms = elapsedMs(since: start, clock: clock)
        let queueForRetry = !isOnline || cloudAttemptError != nil || forceCloudUpgrade
        let offlineReason: String
        if let cloudAttemptError {
            offlineReason = cloudAttemptError
        } else if isOnline {
            offlineReason = onDeviceUnavailableReason ?? "Firebase not configured"
        } else {
            offlineReason = "offline; Vision + Regex first pass queued for cloud"
        }
        return MeterScanOutput(
            provider: heuristic.provider,
            meterSerialNumber: heuristic.serial,
            ocrText: ocr,
            confidencePercent: heuristic.confidence,
            status: queueForRetry ? .queuedForCloud : .done,
            telemetry: InferenceTelemetry(
                taskName: "Meter Plate Scan",
                routingMode: .preferOnDevice,
                engine: queueForRetry ? .queuedOffline : .localVisionAndRules,
                modelName: queueForRetry ? "Vision OCR + Regex (Queued)" : "Vision OCR + Regex",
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

    // MARK: - LA EBEWE Phase II Policy: Equipment Nameplate Scan (PREFER_ON_DEVICE + Cloud ROI Upgrade)

    static func scanEquipmentPlate(
        imageData: Data,
        roomOrZone: String,
        walkTimestamp: String,
        isOnline: Bool,
        forceCloudUpgrade: Bool = false
    ) async -> EquipmentPlateScanOutput {
        let clock = ContinuousClock()
        let start = clock.now
        let ocr = await LocalOCR.recognizeText(in: imageData)
        let threshold = RemoteConfigService.shared.localConfidenceThreshold
        let instructions = Prompts.equipmentPlateExtractionInstructions(
            variant: RemoteConfigService.shared.photoPromptVariant
        )
        let prompt = buildEquipmentPlatePrompt(ocr: ocr, roomOrZone: roomOrZone)

        var cloudAttemptError: String?
        if forceCloudUpgrade && isOnline && FirebaseApp.app() != nil {
            do {
                return try await cloudScanEquipmentPlate(
                    imageData: imageData,
                    ocr: ocr,
                    roomOrZone: roomOrZone,
                    walkTimestamp: walkTimestamp,
                    start: start,
                    clock: clock,
                    upgradedFromLocal: true,
                    fallbackReason: "Wi-Fi reconnected; Gemini ROI nameplate upgrade"
                )
            } catch {
                cloudAttemptError = "cloud upgrade retry needed (\(error.localizedDescription))"
            }
        }

        // 1. Offline-first $0 pass via Apple Vision + SystemLanguageModel.default
        if !forceCloudUpgrade,
           #available(iOS 27.0, *),
           onDeviceUnavailableReason == nil,
           ocr.count < 6_000
        {
            do {
                let session = LanguageModelSession(
                    model: SystemLanguageModel.default,
                    instructions: instructions
                )
                let response = try await session.respond(to: prompt, generating: GeneratedEquipmentPlate.self)
                let gen = response.content
                let category = EquipmentCategory(rawValue: gen.categoryCode.lowercased())
                    ?? inferEquipmentCategory(from: "\(gen.tagName) \(ocr)")
                let confidence = min(100, max(0, gen.confidencePercent))
                let trimmedGlare = gen.glareFlag.trimmingCharacters(in: .whitespacesAndNewlines)
                let normalizedModel = normalizeObscuredPlateValue(gen.modelNumber, brand: gen.manufacturer)
                let normalizedSerial = normalizeObscuredPlateValue(gen.serialNumber, brand: gen.manufacturer)
                let hasMissingIdentity = normalizedModel == "Verify on nameplate"
                    || normalizedSerial == "Verify on nameplate"
                    || ocr.uppercased().contains("GLARE")
                    || ocr.uppercased().contains("OBSCURED")
                let needsUpgrade = confidence < threshold || !trimmedGlare.isEmpty || hasMissingIdentity

                if !needsUpgrade {
                    let item = EquipmentItem(
                        category: category,
                        tagName: cleanField(gen.tagName, fallback: defaultTag(for: category)),
                        roomOrZone: roomOrZone,
                        manufacturer: cleanField(gen.manufacturer, fallback: "Verify on nameplate"),
                        modelNumber: normalizedModel,
                        serialNumber: normalizedSerial,
                        capacityLabel: cleanField(gen.capacityLabel, fallback: "Verify capacity"),
                        fuelType: cleanField(gen.fuelType, fallback: "Electric"),
                        voltagePhase: cleanField(gen.voltagePhase, fallback: "Verify voltage"),
                        ratedKW: max(0.2, gen.ratedKW),
                        quantity: 1,
                        hasVFD: gen.hasVFD,
                        qualityFlag: nil,
                        qualitySuggestedValues: [],
                        walkTimestamp: walkTimestamp,
                        confirmed: true,
                        platePhotoFilename: nil,
                        captureStatus: .done,
                        telemetry: InferenceTelemetry(
                            taskName: "Equipment Plate Scan",
                            routingMode: .preferOnDevice,
                            engine: .appleFoundationModels,
                            modelName: "SystemLanguageModel",
                            latencyMs: elapsedMs(since: start, clock: clock),
                            costLabel: "$0",
                            fallbackReason: nil,
                            upgradedFromLocal: false
                        )
                    )
                    return EquipmentPlateScanOutput(item: item, ocrText: ocr, confidencePercent: confidence)
                }

                if isOnline && FirebaseApp.app() != nil {
                    let escalationReason = trimmedGlare.isEmpty
                        ? "local confidence \(confidence)% < \(threshold)%"
                        : "glare/obscured plate (\(trimmedGlare))"
                    if let cloudOutput = try? await cloudScanEquipmentPlate(
                        imageData: imageData,
                        ocr: ocr,
                        roomOrZone: roomOrZone,
                        walkTimestamp: walkTimestamp,
                        start: start,
                        clock: clock,
                        upgradedFromLocal: true,
                        fallbackReason: escalationReason
                    ) {
                        return cloudOutput
                    }
                }

                let glareMessage = trimmedGlare.isEmpty
                    ? "Nameplate glare or obscured serial/model (\(confidence)%); queued for cloud vision"
                    : trimmedGlare
                let queuedItem = EquipmentItem(
                    category: category,
                    tagName: cleanField(gen.tagName, fallback: defaultTag(for: category)),
                    roomOrZone: roomOrZone,
                    manufacturer: cleanField(gen.manufacturer, fallback: "Verify on nameplate"),
                    modelNumber: normalizedModel,
                    serialNumber: normalizedSerial,
                    capacityLabel: cleanField(gen.capacityLabel, fallback: "Verify capacity"),
                    fuelType: cleanField(gen.fuelType, fallback: "Electric"),
                    voltagePhase: cleanField(gen.voltagePhase, fallback: "Verify voltage"),
                    ratedKW: max(0.2, gen.ratedKW),
                    quantity: 1,
                    hasVFD: gen.hasVFD,
                    qualityFlag: glareMessage,
                    qualitySuggestedValues: ["460V 3-Phase", "208/230V 3-Phase"],
                    walkTimestamp: walkTimestamp,
                    confirmed: false,
                    platePhotoFilename: nil,
                    captureStatus: .queuedForCloud,
                    telemetry: InferenceTelemetry(
                        taskName: "Equipment Plate Scan",
                        routingMode: .preferOnDevice,
                        engine: .queuedOffline,
                        modelName: "SystemLanguageModel (Queued)",
                        latencyMs: elapsedMs(since: start, clock: clock),
                        costLabel: "$0",
                        fallbackReason: isOnline ? "cloud escalation deferred" : "offline; queued for Gemini ROI upgrade",
                        upgradedFromLocal: false
                    )
                )
                return EquipmentPlateScanOutput(item: queuedItem, ocrText: ocr, confidencePercent: confidence)
            } catch {
                logger.info("On-device equipment plate scan failed: \(String(describing: error), privacy: .public)")
            }
        }

        // 2. Cloud Vision escalation when online and Apple FM is unavailable or skipped.
        // Skip when forceCloudUpgrade already attempted and failed to avoid duplicate cloud retries.
        if !forceCloudUpgrade, isOnline, FirebaseApp.app() != nil {
            let reason = onDeviceUnavailableReason ?? "on-device model failed"
            do {
                return try await cloudScanEquipmentPlate(
                    imageData: imageData,
                    ocr: ocr,
                    roomOrZone: roomOrZone,
                    walkTimestamp: walkTimestamp,
                    start: start,
                    clock: clock,
                    upgradedFromLocal: false,
                    fallbackReason: reason
                )
            } catch {
                cloudAttemptError = "cloud escalation deferred (\(error.localizedDescription))"
            }
        }

        // 3. Deterministic Vision OCR + Rules fallback (works offline or on Simulator without Apple FM).
        return heuristicEquipmentFromOCR(
            ocr: ocr,
            roomOrZone: roomOrZone,
            walkTimestamp: walkTimestamp,
            isOnline: isOnline,
            start: start,
            clock: clock,
            cloudAttemptError: cloudAttemptError,
            forceQueueOnFallback: forceCloudUpgrade
        )
    }

    private struct CloudEquipmentPlatePayload: Decodable {
        let categoryCode: String
        let tagName: String
        let manufacturer: String
        let modelNumber: String
        let serialNumber: String
        let capacityLabel: String
        let fuelType: String
        let voltagePhase: String
        let ratedKW: Double
        let hasVFD: Bool
        let confidencePercent: Int
        let glareFlag: String?
    }

    @available(iOS 27.0, *)
    private static func cloudScanEquipmentPlate(
        imageData: Data,
        ocr: String,
        roomOrZone: String,
        walkTimestamp: String,
        start: ContinuousClock.Instant,
        clock: ContinuousClock,
        upgradedFromLocal: Bool,
        fallbackReason: String?
    ) async throws -> EquipmentPlateScanOutput {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let instructions = Prompts.equipmentPlateExtractionInstructions(
            variant: RemoteConfigService.shared.photoPromptVariant
        )
        let plateSchema = Schema.object(
            properties: [
                "categoryCode": .enumeration(
                    values: EquipmentCategory.allCases.map(\.rawValue),
                    description: "ASHRAE equipment class."
                ),
                "tagName": .string(description: "Short equipment tag like CH-2 or RTU-3."),
                "manufacturer": .string(description: "Manufacturer printed on plate."),
                "modelNumber": .string(description: "Exact model number visible, or Verify on nameplate."),
                "serialNumber": .string(description: "Exact serial number visible, or Verify on nameplate."),
                "capacityLabel": .string(description: "Cooling tons, MBH, HP, or kW capacity."),
                "fuelType": .string(description: "Electric, Natural Gas, or Electric / Gas."),
                "voltagePhase": .string(description: "Voltage and phase rating."),
                "ratedKW": .double(description: "Estimated rated kW input."),
                "hasVFD": .boolean(description: "True if VFD or variable speed drive is indicated."),
                "confidencePercent": .integer(description: "Visual reading confidence 0 to 100."),
                "glareFlag": .string(description: "Short glare/obstruction note, or empty if clear.", nullable: true),
            ],
            optionalProperties: ["glareFlag"]
        )

        let roiCropJPEG = await LocalOCR.croppedTextRegionJPEG(from: imageData)
        let prompt = """
        Inspect the attached commercial equipment nameplate image (and zoomed ROI crop when present) directly with vision.
        Read exact manufacturer, model, serial, capacity, voltage/phase, and VFD markings without inventing obscured digits.
        \(buildEquipmentPlatePrompt(ocr: ocr, roomOrZone: roomOrZone))
        """

        var parts: [any Part] = [InlineDataPart(data: imageData, mimeType: "image/jpeg")]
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
                        responseSchema: plateSchema,
                        thinkingConfig: ThinkingConfig(thinkingLevel: .medium)
                    ),
                    systemInstruction: ModelContent(role: "system", parts: [TextPart(instructions)])
                )
                let response = try await model.generateContent([ModelContent(role: "user", parts: parts)])
                guard let text = response.text, let data = text.data(using: .utf8) else {
                    throw HybridAIError.invalidCloudResponse
                }
                let decoded = try JSONDecoder().decode(CloudEquipmentPlatePayload.self, from: data)
                let category = EquipmentCategory(rawValue: decoded.categoryCode.lowercased())
                    ?? inferEquipmentCategory(from: "\(decoded.tagName) \(ocr)")
                let glare = decoded.glareFlag?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let cleanBrand = cleanField(decoded.manufacturer, fallback: "Verify on nameplate")
                let cleanModel = normalizeObscuredPlateValue(decoded.modelNumber, brand: cleanBrand)
                let cleanSerial = normalizeObscuredPlateValue(decoded.serialNumber, brand: cleanBrand)
                let hasMissingIdentity = cleanModel == "Verify on nameplate" || cleanSerial == "Verify on nameplate"
                let hasFlag = !glare.isEmpty || hasMissingIdentity
                let effectiveGlare = !glare.isEmpty ? glare : (hasMissingIdentity ? "Verify obscured model/serial on nameplate" : "")
                let cropTag = roiCropJPEG != nil ? "full plate + ROI crop" : "full plate"
                let combinedReason = [fallbackReason, "multimodal vision (\(cropTag))"]
                    .compactMap { $0 }
                    .joined(separator: " | ")

                let item = EquipmentItem(
                    category: category,
                    tagName: cleanField(decoded.tagName, fallback: defaultTag(for: category)),
                    roomOrZone: roomOrZone,
                    manufacturer: cleanBrand,
                    modelNumber: cleanModel,
                    serialNumber: cleanSerial,
                    capacityLabel: cleanField(decoded.capacityLabel, fallback: "Verify capacity"),
                    fuelType: cleanField(decoded.fuelType, fallback: "Electric"),
                    voltagePhase: cleanField(decoded.voltagePhase, fallback: "Verify voltage"),
                    ratedKW: max(0.2, decoded.ratedKW),
                    quantity: 1,
                    hasVFD: decoded.hasVFD,
                    qualityFlag: hasFlag ? effectiveGlare : nil,
                    qualitySuggestedValues: hasFlag ? ["460V 3-Phase", "208/230V 3-Phase"] : [],
                    walkTimestamp: walkTimestamp,
                    confirmed: !hasFlag,
                    platePhotoFilename: nil,
                    captureStatus: .done,
                    telemetry: InferenceTelemetry(
                        taskName: "Equipment Plate Vision",
                        routingMode: .preferOnDevice,
                        engine: .cloudGemini,
                        modelName: candidateModel,
                        latencyMs: elapsedMs(since: start, clock: clock),
                        costLabel: "~$0.002",
                        fallbackReason: combinedReason,
                        upgradedFromLocal: upgradedFromLocal
                    )
                )
                return EquipmentPlateScanOutput(
                    item: item,
                    ocrText: ocr,
                    confidencePercent: min(100, max(0, decoded.confidencePercent))
                )
            } catch {
                lastError = error
                logger.info("Cloud equipment vision failed on \(candidateModel, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        throw lastError
    }

    // MARK: - Helpers

    private static func buildEquipmentPlatePrompt(ocr: String, roomOrZone: String) -> String {
        """
        Room or zone: \(roomOrZone.isEmpty ? "Mechanical Room B1" : roomOrZone)
        Nameplate OCR text:
        \(ocr.isEmpty ? "(no OCR text)" : ocr)
        """
    }

    static func heuristicEquipmentFromOCR(
        ocr: String,
        roomOrZone: String,
        walkTimestamp: String,
        isOnline: Bool,
        start: ContinuousClock.Instant = ContinuousClock().now,
        clock: ContinuousClock = ContinuousClock(),
        cloudAttemptError: String? = nil,
        forceQueueOnFallback: Bool = false
    ) -> EquipmentPlateScanOutput {
        let upper = ocr.uppercased()
        let category = inferEquipmentCategory(from: "\(roomOrZone) \(ocr)")

        let tagMatch = firstMatch(in: upper, pattern: #"\b(?:CH|RTU|AHU|B|DHW|WH|P|CHWP|MDP)-\d{1,3}(?:\s+[A-Z]+)?\b"#)
        let tagName = tagMatch ?? defaultTag(for: category)

        let brand: String = {
            let candidates = ["Trane", "Carrier", "York", "Daikin", "Lennox", "McQuay", "Bell & Gossett", "Grundfos", "Lochinvar", "A.O. Smith", "Lithonia", "Siemens", "Eaton"]
            for b in candidates where upper.contains(b.uppercased()) {
                return b
            }
            return "Verify on nameplate"
        }()

        let modelMatch = firstMatch(in: upper, pattern: #"(?:MODEL\s*[:#]?\s*)([A-Z0-9-]{4,18})"#)
        let serialMatch = firstMatch(in: upper, pattern: #"(?:SERIAL\s*[:#]?\s*)([A-Z0-9-]{5,18})"#)
        let modelVal = extractCaptureValue(from: upper, prefixPattern: #"MODEL\s*[:#]?\s*([A-Z0-9-]{4,18})"#)
            ?? (modelMatch.map { $0.replacingOccurrences(of: "MODEL:", with: "").trimmingCharacters(in: .whitespaces) })
            ?? "Verify on nameplate"
        let serialVal = extractCaptureValue(from: upper, prefixPattern: #"SERIAL\s*[:#]?\s*([A-Z0-9-]{5,18})"#)
            ?? (serialMatch.map { $0.replacingOccurrences(of: "SERIAL:", with: "").trimmingCharacters(in: .whitespaces) })
            ?? "Verify on nameplate"

        let cleanModel = (modelVal.contains("GLARE") || modelVal.contains("OBSCURED")) ? "Verify on nameplate" : modelVal
        let cleanSerial = (serialVal.contains("GLARE") || serialVal.contains("OBSCURED")) ? "Verify on nameplate" : serialVal

        let tons = firstDouble(in: upper, pattern: #"(\d+(?:\.\d+)?)\s*TONS?"#)
        let hp = firstDouble(in: upper, pattern: #"(\d+(?:\.\d+)?)\s*HP"#)
        let kwParsed = firstDouble(in: upper, pattern: #"(\d+(?:\.\d+)?)\s*KW"#)
        let capacityLabel: String = {
            if let tons { return "\(Int(tons.rounded())) Tons \(category == .chiller ? "Chiller" : "Packaged")" }
            if let hp { return "\(Int(hp.rounded())) HP Motor" }
            if let kwParsed { return String(format: "%.1f kW", kwParsed) }
            return "Verify capacity"
        }()

        let voltagePhase: String = {
            if upper.contains("480") { return "480V 3-Phase" }
            if upper.contains("460") { return "460V 3-Phase" }
            if upper.contains("208/230") || upper.contains("208") { return "208/230V 3-Phase" }
            if upper.contains("277") { return "277V" }
            return "Verify voltage"
        }()

        let hasVFD = upper.contains("VFD") && !upper.contains("NO VFD")
        let hasGlare = upper.contains("GLARE") || upper.contains("OBSCURED") || cleanModel == "Verify on nameplate" || cleanSerial == "Verify on nameplate"
        let confidence = hasGlare ? 61 : 90
        let ratedKW = kwParsed ?? (tons.map { $0 * (category == .chiller ? 0.66 : 1.14) }) ?? (hp.map { $0 * 0.82 }) ?? 12.0
        let fuelType = (category == .boiler || category == .waterHeater) ? "Natural Gas" : (category == .rooftopUnit ? "Electric / Gas" : "Electric")

        let needsQueue = !isOnline || hasGlare || cloudAttemptError != nil || forceQueueOnFallback
        let qualityFlag = hasGlare ? "\(tagName) nameplate obscured by glare; verify model/serial" : nil
        let ms = elapsedMs(since: start, clock: clock)
        let reason: String
        if let cloudAttemptError {
            reason = cloudAttemptError
        } else if !isOnline {
            reason = "offline; Vision OCR first pass queued for Gemini ROI upgrade"
        } else if hasGlare {
            reason = onDeviceUnavailableReason ?? "glare detected; local Vision pass queued"
        } else {
            reason = onDeviceUnavailableReason ?? "Vision OCR + Rules"
        }

        let item = EquipmentItem(
            category: category,
            tagName: tagName,
            roomOrZone: roomOrZone,
            manufacturer: brand,
            modelNumber: cleanModel,
            serialNumber: cleanSerial,
            capacityLabel: capacityLabel,
            fuelType: fuelType,
            voltagePhase: voltagePhase,
            ratedKW: ratedKW,
            quantity: 1,
            hasVFD: hasVFD,
            qualityFlag: qualityFlag,
            qualitySuggestedValues: hasGlare ? ["460V 3-Phase", "208/230V 3-Phase"] : [],
            walkTimestamp: walkTimestamp,
            confirmed: !hasGlare,
            platePhotoFilename: nil,
            captureStatus: needsQueue ? .queuedForCloud : .done,
            telemetry: InferenceTelemetry(
                taskName: "Equipment Plate Scan",
                routingMode: .preferOnDevice,
                engine: needsQueue ? .queuedOffline : .localVisionAndRules,
                modelName: needsQueue ? "Vision OCR + Rules (Queued)" : "Vision OCR + Rules",
                latencyMs: ms,
                costLabel: "$0",
                fallbackReason: reason,
                upgradedFromLocal: false
            )
        )
        return EquipmentPlateScanOutput(item: item, ocrText: ocr, confidencePercent: confidence)
    }

    private static func inferEquipmentCategory(from text: String) -> EquipmentCategory {
        let upper = text.uppercased()
        if upper.contains("CHILLER") || upper.contains("CENTRAVAC") { return .chiller }
        if upper.contains("ROOFTOP") || upper.contains("RTU") || upper.contains("WEATHERMASTER") { return .rooftopUnit }
        if upper.contains("BOILER") { return .boiler }
        if upper.contains("HEAT PUMP") || upper.contains("SPLIT") { return .splitHeatPump }
        if upper.contains("WATER HEATER") || upper.contains("DHW") { return .waterHeater }
        if upper.contains("PUMP") || upper.contains("MOTOR") || upper.contains("FAN") { return .fanPumpMotor }
        if upper.contains("TROFFER") || upper.contains("LIGHT") || upper.contains("LED") { return .lightingFixture }
        if upper.contains("BMS") || upper.contains("THERMOSTAT") || upper.contains("CONTROLLER") { return .bmsControls }
        if upper.contains("SWITCHGEAR") || upper.contains("PANEL") { return .electricalPanel }
        return .rooftopUnit
    }

    private static func defaultTag(for category: EquipmentCategory) -> String {
        switch category {
        case .chiller: return "CH-2"
        case .rooftopUnit: return "RTU-3"
        case .boiler: return "B-1"
        case .splitHeatPump: return "HP-1"
        case .waterHeater: return "DHW-1"
        case .fanPumpMotor: return "P-1"
        case .lightingFixture: return "LTG-1"
        case .bmsControls: return "BMS-1"
        case .electricalPanel: return "MDP-1"
        }
    }

    private static func cleanField(_ value: String, fallback: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }

    private static func normalizeObscuredPlateValue(_ raw: String, brand: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let obscuredTokens = ["verify", "obscured", "glare", "unknown", "unreadable", "n/a", "none", "pending", "illegible"]
        if trimmed.isEmpty || obscuredTokens.contains(where: { lower.contains($0) }) {
            return "Verify on nameplate"
        }
        // Reject product-line words mistaken for model/serial numbers when no digits are present.
        if lower == "weathermaster" || lower == brand.lowercased() || !trimmed.contains(where: \.isNumber) {
            return "Verify on nameplate"
        }
        return trimmed
    }

    private static func extractCaptureValue(from text: String, prefixPattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: prefixPattern) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1
        else { return nil }
        return ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func firstDouble(in text: String, pattern: String) -> Double? {
        guard let val = extractCaptureValue(from: text, prefixPattern: pattern) else { return nil }
        return Double(val)
    }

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
