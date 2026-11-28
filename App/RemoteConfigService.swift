import FirebaseCore
import FirebaseRemoteConfig
import Foundation
import OSLog

/// Reads cloud model names and prompt variants from Firebase Remote Config, falling back to
/// in-code defaults so the app works without any console setup.
@MainActor
final class RemoteConfigService {
    static let shared = RemoteConfigService()

    enum Keys {
        static let cloudModelName = "cloud_model_name"
        static let notePromptVariant = "note_prompt_variant"
        static let photoPromptVariant = "photo_prompt_variant"
        static let summaryPromptVariant = "summary_prompt_variant"
    }

    static let defaultCloudModelName = "gemini-4-hydrogen"
    static let defaultPromptVariant = "default"

    private let logger = Logger(subsystem: "co.wattwalk", category: "remote-config")
    private var configured = false

    private init() {}

    var cloudModelName: String {
        stringValue(forKey: Keys.cloudModelName, fallback: Self.defaultCloudModelName)
    }

    var notePromptVariant: String {
        stringValue(forKey: Keys.notePromptVariant, fallback: Self.defaultPromptVariant)
    }

    var photoPromptVariant: String {
        stringValue(forKey: Keys.photoPromptVariant, fallback: Self.defaultPromptVariant)
    }

    var summaryPromptVariant: String {
        stringValue(forKey: Keys.summaryPromptVariant, fallback: Self.defaultPromptVariant)
    }

    func configureAndFetch() {
        guard FirebaseApp.app() != nil else { return }
        let remoteConfig = RemoteConfig.remoteConfig()
        if !configured {
            let settings = RemoteConfigSettings()
            #if DEBUG
                settings.minimumFetchInterval = 0
            #else
                settings.minimumFetchInterval = 3600
            #endif
            remoteConfig.configSettings = settings
            remoteConfig.setDefaults([
                Keys.cloudModelName: Self.defaultCloudModelName as NSObject,
                Keys.notePromptVariant: Self.defaultPromptVariant as NSObject,
                Keys.photoPromptVariant: Self.defaultPromptVariant as NSObject,
                Keys.summaryPromptVariant: Self.defaultPromptVariant as NSObject,
            ])
            configured = true
        }

        Task {
            do {
                let status = try await remoteConfig.fetchAndActivate()
                logger.info("Remote Config fetch status: \(status.rawValue)")
            } catch {
                logger.info(
                    "Remote Config fetch skipped, using defaults: \(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }

    private func stringValue(forKey key: String, fallback: String) -> String {
        guard FirebaseApp.app() != nil else { return fallback }
        let value = RemoteConfig.remoteConfig().configValue(forKey: key).stringValue
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }
}
