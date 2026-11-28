import FirebaseAppCheck
import FirebaseCore
import OSLog
import SwiftUI

@main
struct WattwalkApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = WalkStore()

    var body: some Scene {
        WindowGroup {
            WalksHomeView(store: store)
        }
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
            AppCheck.setAppCheckProviderFactory(AppAttestProviderFactory())
        #endif
        FirebaseApp.configure()
        RemoteConfigService.shared.configureAndFetch()
        return true
    }
}
