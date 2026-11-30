# AGENTS.md

Instructions for any coding agent working in this repo (Antigravity, Claude Code, Codex, Cursor). Read this file, then `HACKATHON.md`, before doing anything.

## What this is

Wattwalk: a field capture app for commercial energy auditors, rebuilt from scratch for the #BuildHybridAI 2026 hackathon (Devpost, sponsored by Google). The app uses **hybrid AI on iOS**: Apple's on-device model (Foundation Models) when it can do the job, Gemini in the cloud through **Firebase AI Logic** when it cannot. Deadline: **Monday Nov 30, 2026, 2:00 PM PT**.

`HACKATHON.md` has the full contest rules, the judging criteria and the requirement checklist. Every decision should raise the score on those four criteria: hybrid inference doing real work, a complete product experience, a credible real-world problem, and a non-obvious idea.

## Current state (2026-11-30)

- SwiftUI app, iOS 27 only, iPhone only, paired with a Chrome `/judge` companion in `web/` (Firebase JS SDK `13.4.0`, hosted at `https://judge.wattwalk.co` on Cloudflare Pages and mirrored at `https://wattwalk-judge.web.app` on Firebase Hosting) and an App-Check-protected Cloud Function (`functions/index.js`, `screenRooftopSolar`).
- Firebase iOS SDK `13.1.1` (`FirebaseCore`, `FirebaseAILogic`, `FirebaseAppCheck`, `FirebaseRemoteConfig`, `FirebaseFirestore`, `FirebaseAuth`, `FirebaseStorage`).
- `App/WattwalkApp.swift`: app entry. Sets up App Check (debug provider in Debug, App Attest in Release), configures Firestore 100 MB persistent offline cache, Remote Config, and anonymous auth.
- `App/HybridAI.swift`: routing service using `SystemLanguageModel.default` + `LanguageModelSession` offline/on-device, `firebaseAI.geminiLanguageModel(name:)` for cloud `LanguageModelSession` fallback, and `firebaseAI.generativeModel` (`gemini-4-neon` with automatic `gemini-4-hydrogen` fallback) for multimodal Vision ROI upgrades.
- `App/PrivacyRedactor.swift`: strict `ONLY_ON_DEVICE` tenant lease/CISR PII scrubber with zero Firebase imports (`0B` raw PII to cloud).
- `App/HybridFieldTools.swift`, `App/LiveLadderSessionService.swift`, `App/SolarScreeningService.swift`, `App/CloudComplianceService.swift`, `App/RoomPlanSpatialService.swift`, `App/ASHRAE211Engine.swift`, `App/ESPMExporter.swift`: shared `FoundationModels.Tool` streaming copilot, Gemini Live API Ladder Mode, 3-tier rooftop solar screening, walkthrough video/PDF/Server-Template/Maps/Search/Code-Execution services, RoomPlan LiDAR math, and 3-page PDF + ESPM/BuildingSync XML exports.
- Unit tests (`WattwalkTests`, 35/35) pass on iOS Simulator; physical iPhone E2E verified via `WattwalkPhysicalE2EUITests`; TestFlight public link live with Build `1.0.0 (3)` uploaded.

## Next steps

1. Keep TestFlight Build `1.0.0 (3)` stable (no risky app changes before 2:00 PM PT) and keep `gemini-4-hydrogen` free-tier fallback ready for Dec 10 to 16 judging.
2. Verify App Check reCAPTCHA domains for `https://judge.wattwalk.co` and `https://wattwalk-judge.web.app`.
3. Record and upload the public YouTube demo video (<= 3 minutes) showing physical iPhone Airplane Mode + reconnect + Live Ladder + CC-BY walkthrough video + Chrome `/judge`.
4. Add the YouTube URL to `README.md` and `docs/DEVPOST.md`, flip `mrbese/wattwalk-hybrid` public after Omer's approval, and submit on Devpost before Monday Nov 30, 2026, 2:00 PM PT.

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
