import FirebaseAILogic
import FirebaseCore
import Foundation
import FoundationModels
import OSLog

/// Hybrid inference through Firebase AI Logic: Apple's on-device model first, Gemini in the
/// cloud when the device model is unavailable or cannot take the request.
///
/// Both paths use Apple's Foundation Models `LanguageModelSession`. The cloud model is the
/// Firebase AI Logic `GeminiLanguageModel` (Gemini Developer API backend, protected by App
/// Check), so every cloud call goes through Firebase AI Logic. Needs iOS 27; on older systems
/// `respond` throws `HybridAIError.unsupportedOS`.
@MainActor
enum HybridAI {
    /// The cloud model. Free on the Gemini Developer API.
    static let cloudModelName = "gemini-4-hydrogen"

    enum Source: String, Sendable {
        case onDevice = "on_device"
        case cloud
    }

    /// How a feature wants to run.
    enum Mode: Sendable {
        /// Device model when available, cloud otherwise or when the device model fails.
        case preferOnDevice
        /// Never leaves the phone. Throws when the device model is unavailable.
        case onDeviceOnly
        /// Always the cloud model.
        case cloudOnly
    }

    struct Reply: Sendable {
        let text: String
        let source: Source
        /// Why the device model was skipped, when the reply came from the cloud in
        /// `preferOnDevice` mode.
        let fallbackReason: String?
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

    static func respond(
        to prompt: String,
        instructions: String,
        mode: Mode = .preferOnDevice
    ) async throws -> Reply {
        guard #available(iOS 27.0, *) else { throw HybridAIError.unsupportedOS }

        switch mode {
        case .cloudOnly:
            return try await cloud(prompt, instructions: instructions, fallbackReason: nil)
        case .onDeviceOnly:
            if let reason = onDeviceUnavailableReason {
                throw HybridAIError.onDeviceUnavailable(reason)
            }
            return try await onDevice(prompt, instructions: instructions)
        case .preferOnDevice:
            if let reason = onDeviceUnavailableReason {
                return try await cloud(prompt, instructions: instructions, fallbackReason: reason)
            }
            do {
                return try await onDevice(prompt, instructions: instructions)
            } catch {
                logger.info(
                    "On-device model failed, using cloud: \(String(describing: error), privacy: .public)"
                )
                return try await cloud(
                    prompt, instructions: instructions, fallbackReason: "on-device model failed")
            }
        }
    }

    @available(iOS 27.0, *)
    private static func onDevice(_ prompt: String, instructions: String) async throws -> Reply {
        let session = LanguageModelSession(
            model: SystemLanguageModel.default, instructions: instructions)
        let response = try await session.respond(to: prompt)
        return Reply(text: response.content, source: .onDevice, fallbackReason: nil)
    }

    @available(iOS 27.0, *)
    private static func cloud(
        _ prompt: String, instructions: String, fallbackReason: String?
    ) async throws -> Reply {
        guard FirebaseApp.app() != nil else { throw HybridAIError.firebaseNotConfigured }
        let ai = FirebaseAI.firebaseAI(backend: .googleAI())
        let model = ai.geminiLanguageModel(name: cloudModelName)
        let session = LanguageModelSession(model: model, instructions: instructions)
        let response = try await session.respond(to: prompt)
        return Reply(text: response.content, source: .cloud, fallbackReason: fallbackReason)
    }
}

enum HybridAIError: Error, Equatable {
    case unsupportedOS
    case firebaseNotConfigured
    case onDeviceUnavailable(String)
}
