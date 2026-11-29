# Wattwalk Security & Privacy Architecture

## 1. App Check & Replay Protection

- **iOS (`App/WattwalkApp.swift`):** Registers `AppCheckDebugProviderFactory` in `#if DEBUG` and `ProductionAppCheckProviderFactory` (`AppAttestProvider` with `DeviceCheckProvider` fallback) in Release/TestFlight strictly before `FirebaseApp.configure()`.
- **Entitlements (`Config/Wattwalk.entitlements`):** `com.apple.developer.devicecheck.appattest-environment` is set to `production` for Release/TestFlight archive integrity.
- **Limited-Use Tokens (`App/HybridAI.swift`, `App/CloudComplianceService.swift`):** Every `FirebaseAI` client initializes with `FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true)` for 5-minute single-use replay protection.
- **Web (`web/src/services/firebase.ts`):** Uses `ReCaptchaV3Provider` in production and localhost-only debug tokens (`FIREBASE_APPCHECK_DEBUG_TOKEN` gated to `window.location.hostname === 'localhost'`).

## 2. True `ONLY_ON_DEVICE` Tenant PII Wall

- [`App/PrivacyRedactor.swift`](../App/PrivacyRedactor.swift) does **not** import `FirebaseAILogic`, `FirebaseStorage`, or `FirebaseFirestore`.
- **Regex-First Scrubbing:** Emails (`[REDACTED_EMAIL]`), US phone numbers (`[REDACTED_PHONE]`), labeled/numeric account numbers (`[REDACTED_ACCOUNT]`), and tenant/signer names (`[REDACTED_NAME]`) are stripped deterministically before any on-device `SystemLanguageModel.default` prompt runs.
- **Belt-and-Suspenders Output Scrub:** Even the locally generated summary sentence is re-passed through `PrivacyRedactor.scrubPII(in:)` before constructing a `PrivacyReceipt` with `bytesSentToCloud = 0`.
- **Cloud Isolation:** [`App/CloudComplianceService.swift`](../App/CloudComplianceService.swift) receives only non-PII meter/lobby snapshots, walkthrough video, and sanitized numeric property counts; raw tenant lease text is never passed to cloud APIs.

## 3. Firestore & Storage Security Rules

- **`firestore.rules`:**
  - `buildings/{buildingId}` requires `request.auth != null` and blocks modifications or deletions on `isImmutableDemo == true`.
  - `privacyReceipts/{receiptId}` is strictly append-only (`allow update, delete: if false`) and enforces `request.resource.data.bytesSentToCloud == 0`.
- **`storage.rules`:**
  - `walkthroughs/{uid}/{fileName}` and `bills/{uid}/{fileName}` require `request.auth != null && request.auth.uid == uid` and cap uploads below `50 MB`.

## 4. Secrets Hygiene & Spend Governance

- `Config/GoogleService-Info.plist`, `web/.env`, `web/.env.*` (except `web/.env.example`), `*.p8`, `*.p12`, and service account JSONs are excluded in `.gitignore`.
- Cloud model selection (`cloud_model_name`, default `gemini-4-neon`) and confidence thresholds (`local_confidence_threshold`, default `82`) are remotely controllable via Firebase Remote Config so models can be rotated or throttled without an app update.
- Use Firebase AI Logic / Google Cloud Billing budget alerts and per-API quota caps to prevent runaway spend during public judging.
