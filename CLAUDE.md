# CLAUDE.md

Read `HACKATHON.md` first. It holds the contest rules, the deadline (Nov 30, 2:00 PM PT), the judging criteria, the requirement checklist and the working rules for this repo.

- iOS app, SwiftUI, Firebase iOS SDK 13.1.1. The project is generated: edit `project.yml`, then run `xcodegen generate`.
- Build check: `xcodebuild -project WattwalkHybrid.xcodeproj -scheme Wattwalk -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData -quiet build`.
- This repo will be public. Never commit secrets, `GoogleService-Info.plist`, private plans or local paths.
- The private `mrbese/wattwalk` repo is the earlier Wattwalk build. Reference only.
