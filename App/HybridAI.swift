import FirebaseAILogic
import FirebaseCore
import Foundation
import FoundationModels
import OSLog

/// Hybrid inference through Firebase AI Logic:
/// - Notes, site details, and walk summaries run on device first (private, works offline) using
///   Apple's `SystemLanguageModel.default` in a `LanguageModelSession`, falling back to
///   `FirebaseAI.geminiLanguageModel(name:)` only when the device model cannot run.
/// - Nameplate photo reading runs in the cloud first via `FirebaseAI.generativeModel` (multimodal
///   image + JSON schema), falling back to local Vision OCR + `SystemLanguageModel.default` when
///   offline or when the cloud call fails, and queuing the item for cloud upgrade.
@MainActor
enum HybridAI {
    static var cloudModelName: String {
        RemoteConfigService.shared.cloudModelName
    }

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

    /// A short, user-facing reason the on-device model cannot run, or nil when it can.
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

    // MARK: - Plain text hybrid call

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

    // MARK: - Policy 1: Notes and site details (on device first)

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

    // MARK: - Policy 2: Nameplate photo + note (cloud first, on-device OCR fallback + queue)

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

    // MARK: - Policy 1: Walk summary (on device first)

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

    // MARK: - Private helpers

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
        let ai = FirebaseAI.firebaseAI(backend: .googleAI())
        let model = ai.geminiLanguageModel(name: cloudModelName)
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
        let ai = FirebaseAI.firebaseAI(backend: .googleAI())
        let model = ai.geminiLanguageModel(name: cloudModelName)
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
        let ai = FirebaseAI.firebaseAI(backend: .googleAI())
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
        let model = ai.generativeModel(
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
