# Wattwalk Security & Privacy Architecture

## 1. App Check & Replay Protection

- **iOS ([`App/WattwalkApp.swift`](../App/WattwalkApp.swift#L49-L56)):** Registers `AppCheckDebugProviderFactory` in `#if DEBUG` and `ProductionAppCheckProviderFactory` (`AppAttestProvider` with `DeviceCheckProvider` fallback) in Release/TestFlight strictly before `FirebaseApp.configure()`.
- **Entitlements ([`Config/Wattwalk.entitlements`](../Config/Wattwalk.entitlements)):** `com.apple.developer.devicecheck.appattest-environment` is set to `production` for Release/TestFlight archive integrity.
- **Limited-Use Tokens across All iOS Firebase AI Logic Clients:** Every `FirebaseAI` client initializes with `useLimitedUseAppCheckTokens: true` for 5-minute single-use replay protection:
  - [`App/HybridAI.swift`](../App/HybridAI.swift#L16-L18) (`.googleAI()` for hybrid `LanguageModelSession` fallback and Vision ROI upgrades).
  - [`App/CloudComplianceService.swift`](../App/CloudComplianceService.swift#L20-L26) (`.googleAI()` and `.agentPlatform(location: "global")` for multimodal PDF/video, grounding, Code Execution, and Server Prompt Templates).
  - [`App/LiveLadderSessionService.swift`](../App/LiveLadderSessionService.swift#L117) (`.googleAI()` for Gemini Live API `LiveSession` hands-free audio/camera streaming).
  - [`App/SolarScreeningService.swift`](../App/SolarScreeningService.swift#L95) (`.googleAI()` for Tier B Google Maps Grounding).
- **Single-Use App Check Enforcement on Solar Cloud Function ([`App/SolarScreeningService.swift`](../App/SolarScreeningService.swift#L43), [`functions/index.js`](../functions/index.js#L24-L36)):** Tier A rooftop solar screening requests an explicit single-use token via `AppCheck.appCheck().limitedUseToken()` and passes it in the `X-Firebase-AppCheck` header. The Gen 2 Cloud Function (`screenRooftopSolar`) verifies and consumes the token via `getAppCheck().verifyToken(appCheckToken, { consume: true })` before proxying Google Maps Geocoding/Solar API using the server-only secret `GOOGLE_SOLAR_API_KEY`.
- **Web ([`web/src/services/firebase.ts`](../web/src/services/firebase.ts#L71-L74), [`web/src/services/hybridAI.ts`](../web/src/services/hybridAI.ts#L51-L54)):** Uses `ReCaptchaEnterpriseProvider` in production (`initializeAppCheck` with `isTokenAutoRefreshEnabled: true`), localhost-only debug tokens (`FIREBASE_APPCHECK_DEBUG_TOKEN` gated to `window.location.hostname === 'localhost'` at [`#L51-L53`](../web/src/services/firebase.ts#L51-L53)), and `useLimitedUseAppCheckTokens: true` in `getAI(...)`.

## 2. True `ONLY_ON_DEVICE` Tenant PII Wall

- [`App/PrivacyRedactor.swift`](../App/PrivacyRedactor.swift) does **not** import `FirebaseAILogic`, `FirebaseStorage`, or `FirebaseFirestore`.
- **Regex-First Scrubbing:** Emails (`[REDACTED_EMAIL]`), US phone numbers (`[REDACTED_PHONE]`), labeled/numeric account numbers (`[REDACTED_ACCOUNT]`), and tenant/signer names (`[REDACTED_NAME]`) are stripped deterministically before any on-device `SystemLanguageModel.default` prompt runs.
- **Belt-and-Suspenders Output Scrub:** Even the locally generated summary sentence is re-passed through `PrivacyRedactor.scrubPII(in:)` before constructing a `PrivacyReceipt` with `bytesSentToCloud = 0`.
- **Non-PII Copilot Tool Context ([`App/HybridFieldTools.swift`](../App/HybridFieldTools.swift#L26-L90)):** Shared `FoundationModels.Tool` functions run identically on-device (`SystemLanguageModel.default`) and in cloud fallback (`geminiLanguageModel(name:)`), but receive only `FieldAuditToolContext`, a strictly non-PII `Sendable` snapshot containing building ID, floor area, checklist/glare counts, DQC rule IDs, baseline energy metrics, ECM summaries, and an integer `privacyReceiptsCount` (never raw tenant lease text or signer data).
- **Cloud Isolation:** [`App/CloudComplianceService.swift`](../App/CloudComplianceService.swift) receives only non-PII meter/lobby snapshots, walkthrough video, and sanitized numeric property counts; raw tenant lease text is never passed to cloud APIs.

## 3. Firestore & Storage Security Rules

- **`firestore.rules`:**
  - `buildings/{buildingId}` requires `request.auth != null` and blocks modifications or deletions on `isImmutableDemo == true`.
  - `privacyReceipts/{receiptId}` is strictly append-only (`allow update, delete: if false`) and enforces `request.resource.data.bytesSentToCloud == 0`.
- **`storage.rules`:**
  - `walkthroughs/{uid}/{fileName}` and `bills/{uid}/{fileName}` require `request.auth != null && request.auth.uid == uid` and cap uploads below `50 MB`.

## 4. Secrets Hygiene & Spend Governance

- `Config/GoogleService-Info.plist`, `web/.env`, `web/.env.*` (except `web/.env.example`), `.wrangler/`, `web/.wrangler/`, `*.p8`, `*.p12`, and service account JSONs are excluded in `.gitignore`.
- Cloud model selection (`cloud_model_name`, default `gemini-4-neon` with automatic fallback to `gemini-4-hydrogen`) and confidence thresholds (`local_confidence_threshold`, default `82`) are remotely controllable via Firebase Remote Config so models can be rotated or throttled without an app update.
- Use Firebase AI Logic / Google Cloud Billing budget alerts and per-API quota caps to prevent runaway spend during public judging.
