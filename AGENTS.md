# AGENTS.md

Wattwalk is an iOS 27 SwiftUI + Chrome `/judge` hybrid AI app for LA EBEWE energy audits.
It combines on-device Apple Foundation Models and Chrome Gemini Nano with Firebase AI Logic.

## Build & Test

- Edit `project.yml`, run `xcodegen generate`, commit both `project.yml` and `WattwalkHybrid.xcodeproj`.
- iOS build: `xcodebuild -project WattwalkHybrid.xcodeproj -scheme Wattwalk -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData -quiet build`
- iOS test: `xcodebuild -project WattwalkHybrid.xcodeproj -scheme Wattwalk -destination 'platform=iOS Simulator,name=<Simulator>' -only-testing:WattwalkTests test`
- Web build: `cd web && npm run build`

## Config

- Copy `Config/GoogleService-Info.example.plist` -> `Config/GoogleService-Info.plist` and `web/.env.example` -> `web/.env.local` (git-ignored). Both work offline without keys.

## Rules

- Never commit secrets or local paths. No em/en dashes. Keep builds green.
