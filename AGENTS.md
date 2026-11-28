# AGENTS.md

Instructions for any coding agent working in this repo (Antigravity, Claude Code, Codex, Cursor). Read this file, then `HACKATHON.md`, before doing anything.

## What this is

Wattwalk: a field capture app for commercial energy auditors, rebuilt from scratch for the #BuildHybridAI 2026 hackathon (Devpost, sponsored by Google). The app uses **hybrid AI on iOS**: Apple's on-device model (Foundation Models) when it can do the job, Gemini in the cloud through **Firebase AI Logic** when it cannot. Deadline: **Monday Nov 30, 2026, 2:00 PM PT**.

`HACKATHON.md` has the full contest rules, the judging criteria and the requirement checklist. Every decision should raise the score on those four criteria: hybrid inference doing real work, a complete product experience, a credible real-world problem, and a non-obvious idea.

## Current state (2026-11-27)

- SwiftUI app, iOS 27 only, iPhone only. Firebase iOS SDK 13.1.1 (FirebaseCore, FirebaseAILogic, FirebaseAppCheck, FirebaseRemoteConfig).
- `App/WattwalkApp.swift`: app entry. Sets up App Check (debug provider in Debug, App Attest in Release), then `FirebaseApp.configure()`. Skips Firebase when `Config/GoogleService-Info.plist` is missing.
- `App/HybridAI.swift`: the routing service. Three modes: prefer on device, on device only, cloud only. Both paths use Apple's `LanguageModelSession`; the cloud path passes Firebase AI Logic's `geminiLanguageModel(name: "gemini-4-hydrogen")` (Gemini Developer API backend) into it. Every reply records which model answered and why it fell back. Firebase SDK 13 has no `HybridModel` on iOS, so the app routes itself.
- `App/HybridCheckView.swift`: placeholder home screen that runs one prompt in each mode. The real feature replaces it.
- Builds for the iOS Simulator. **Never run on a device.** The App Check debug token is not registered yet, so cloud calls fail until it is.

## Next steps

1. Pick the feature that carries the hybrid story (the proposal is in `HACKATHON.md` section 4: auditors capturing equipment in basements and mechanical rooms with no signal; on device first, cloud for hard reads when signal returns). Confirm it with Omer before building.
2. Run on a simulator, copy the App Check debug token from the console log, register it in the Firebase console (App Check, Manage debug tokens), and confirm the cloud path answers.
3. Build the feature end to end: capture, on-device result, cloud fallback, a visible "answered on device / in the cloud" indicator, and an offline queue that retries in the cloud when the network returns.
4. Move model names and prompt variants to Remote Config; consider Firebase server prompt templates so prompts are not in the public repo.
5. Run on a real iPhone with Apple Intelligence, record the demo video (3 minutes or less), write the Devpost text, and set up a TestFlight public link for judges.

## Build

- The Xcode project is generated. Edit `project.yml`, then run `xcodegen generate`. Commit both `project.yml` and `WattwalkHybrid.xcodeproj`.
- Build check: `xcodebuild -project WattwalkHybrid.xcodeproj -scheme Wattwalk -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData -quiet build`
- `Config/GoogleService-Info.plist` is git-ignored. Download it from the Firebase console (project `fb-ailogic26vrt-3291`, iOS app `co.wattwalk.app.dev`) into `Config/`.

## Rules

- **This repo will be public.** Never commit secrets, API keys, `GoogleService-Info.plist`, service account files, personal data, or paths from the developer's machine.
- **No em dashes** (the long dash character) anywhere: code, comments, docs, UI text, commit messages. Use periods, commas, colons or parentheses.
- Make file changes with the editor's file editing tools, not with shell scripts that rewrite files.
- Keep the build green. After every change, run the build check above before committing.
- Commit straight to `main` with a short imperative subject and a body that says what changed and how it was verified. No pull requests.
- Ask Omer before: making the repo public, changing anything in the Firebase or Google Cloud console, spending money, or submitting on Devpost.
- Write plainly. No marketing filler in docs, UI copy or the Devpost text.
