import FirebaseAppCheck
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import OSLog
import SwiftUI

@main
struct WattwalkApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = BenchmarkStore()
    @AppStorage("wattwalk.appearanceMode") private var appearanceMode: String = "dark"

    private var preferredScheme: ColorScheme? {
        switch appearanceMode {
        case "light": return .light
        case "dark": return .dark
        default: return .dark
        }
    }

    var body: some Scene {
        WindowGroup {
            BuildingsHomeView(store: store)
                .preferredColorScheme(preferredScheme)
        }
    }
}

final class ProductionAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> (any AppCheckProvider)? {
        AppAttestProvider(app: app) ?? DeviceCheckProvider(app: app)
    }
}

/// Starts Firebase before any view exists. App Check must be set up before
/// `FirebaseApp.configure()`, because Firebase AI Logic refuses cloud calls without it.
final class AppDelegate: NSObject, UIApplicationDelegate {
    private let logger = Logger(subsystem: "co.wattwalk", category: "firebase")

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
            logger.error("GoogleService-Info.plist missing: cloud AI is off. See README.")
            return true
        }
        #if DEBUG
            // Prints a debug token to the console on first launch. Register it in the
            // Firebase console under App Check > Apps > Manage debug tokens.
            AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
            AppCheck.setAppCheckProviderFactory(ProductionAppCheckProviderFactory())
        #endif
        FirebaseApp.configure()

        let settings = FirestoreSettings()
        settings.cacheSettings = PersistentCacheSettings(sizeBytes: 100 * 1024 * 1024 as NSNumber)
        Firestore.firestore().settings = settings

        RemoteConfigService.shared.configureAndFetch()

        Task {
            do {
                if Auth.auth().currentUser == nil {
                    let result = try await Auth.auth().signInAnonymously()
                    logger.info("Signed in anonymously: \(result.user.uid, privacy: .private)")
                }
            } catch {
                logger.info(
                    "Anonymous auth skipped: \(error.localizedDescription, privacy: .public)"
                )
            }
        }
        return true
    }
}
