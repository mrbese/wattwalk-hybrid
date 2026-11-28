# Wattwalk

Field capture for commercial energy auditors, with hybrid AI: Apple's on-device model when it can do the job, Gemini in the cloud through Firebase AI Logic when it cannot. Built for #BuildHybridAI 2026.

## Why hybrid

Auditors spend their day in basements, mechanical rooms and on roofs, where signal is weak or gone. The app keeps working on the device there and uses the cloud model when a task needs it and the network is back.

## How it uses Firebase AI Logic

`App/HybridAI.swift` routes every request:

- **On device:** Apple Foundation Models (`SystemLanguageModel`) through a `LanguageModelSession`.
- **Cloud:** Firebase AI Logic's Gemini model (Gemini Developer API backend), passed into the same `LanguageModelSession`, so prompts and outputs are handled the same way.
- **App Check** protects every cloud call (`App/WattwalkApp.swift`).
- Each reply records which model answered and why the app fell back.

## Run it

Requirements: Xcode 27, iOS 27, [XcodeGen](https://github.com/yonaskolb/XcodeGen). The on-device model needs an iPhone with Apple Intelligence turned on.

1. Create a Firebase project, enable Firebase AI Logic (Gemini Developer API) and App Check, and register an iOS app with bundle id `co.wattwalk.app.dev` (or change it in `project.yml`).
2. Download `GoogleService-Info.plist` into `Config/`. It is git-ignored.
3. `xcodegen generate`, then open `WattwalkHybrid.xcodeproj` and run the `Wattwalk` scheme.
4. On first launch a Debug build prints an App Check debug token in the console. Add it in the Firebase console under App Check, Manage debug tokens.

## License

GNU Affero General Public License v3.0. See `LICENSE`.
