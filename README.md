# Wattwalk: Hybrid AI for LA EBEWE Phase I Benchmarking

Wattwalk is a native iOS 27 field compliance app (paired with a thin Chrome `/judge` desktop filing desk) built for **#BuildHybridAI 2026**. It helps commercial energy auditors and building managers complete City of Los Angeles **EBEWE Phase I** annual benchmarking (LAMC 91.9701-91.9712) in subterranean utility vaults where cellular reception drops out, while enforcing a strict on-device privacy boundary for tenant lease and utility PII.

## For Judges (Fast Path)

- **Web Filing Desk (`/judge`):** Live at `https://fb-ailogic26vrt-3291.web.app/judge` (Firebase Hosting from `web/`, synced with iOS over Cloud Firestore). Also runs in local demo preview without credentials when cloned.
- **TestFlight Public Link (iOS 27):** `https://testflight.apple.com/join/gKQfgFSs` (Build `1.0.0 (2)`, `Hackathon Judges` public group, submitted for Beta App Review).
- **YouTube Demo Video (<= 3 min):** Pending recording on physical iPhone.
- **1-Tap Demo Flow Inside the iOS App:**
  1. Launch Wattwalk and tap **Launch Wilshire Walkthrough** (`Wilshire Plaza Tower`, `T00021` -> `999000000021`, `84,500` CBC sq ft).
  2. Toggle **ONLINE** / **VAULT OFFLINE** (or enable Airplane Mode). Scan the sample LADWP Electric (`PM00209-00042119`) and SoCalGas (`48291037`) plates using on-device Apple Vision + Foundation Models (`$0`).
  3. Open **2B. Tenant Lease & CISR Redaction**, load the sample lease with PII, and run **Redact On-Device (0B to Cloud)**. Inspect the **Privacy Receipts** sheet (`0B Raw PII to Cloud`).
  4. Reconnect **ONLINE**, generate the **10s Demo Video**, and run **gemini-4-neon Cross-Check** to surface **Go Back & Verify** cards with `MM:SS` timestamps and 1-tap fixes.
  5. Open **03 Bills** and tap **Sample 6-Page PDF** to see `40x` CT multipliers, `SMALL + LARGE` compound water dials (`HCF = ccf`), `LASAN` Sewer/Fire exclusion, and the 17-rule DQC scorecard catching the intentional July billing gap.

## Where Firebase AI Logic Is Called

| File & Line | Platform | API & Mode | Purpose |
| --- | --- | --- | --- |
| [`App/HybridAI.swift#L17`](App/HybridAI.swift#L17) | iOS 27 | `FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true)` | App Check replay-protected Firebase AI Logic client |
| [`App/HybridAI.swift#L354`](App/HybridAI.swift#L354) | iOS 27 | `firebaseAI.generativeModel` (`cloudScanMeterPlate`) | Cloud vision escalation & Wi-Fi upgrade for meter plates (`PREFER_ON_DEVICE`) |
| [`App/HybridAI.swift#L467`](App/HybridAI.swift#L467) | iOS 27 | `firebaseAI.geminiLanguageModel(name:)` inside `LanguageModelSession` | Cloud fallback for lobby hours & Property Use Details (`PREFER_ON_DEVICE`) |
| [`App/HybridAI.swift#L758`](App/HybridAI.swift#L758) | iOS 27 | `firebaseAI.generativeModel` (`cloudScanEquipmentPlate`) | Cloud escalation & Wi-Fi upgrade for glared/obscured chiller & RTU nameplates (`PREFER_ON_DEVICE`) |
| [`App/HybridFieldTools.swift#L268`](App/HybridFieldTools.swift#L268) | iOS 27 | `firebaseAI.geminiLanguageModel(name:)` inside `LanguageModelSession(model:tools:)` | Hybrid Field Copilot sharing 3 `FoundationModels.Tool` implementations across on-device & cloud Gemini |
| [`App/LiveLadderSessionService.swift#L125`](App/LiveLadderSessionService.swift#L125) | iOS 27 | `ai.liveModel(modelName:)` (`LiveSession`) | Live Ladder Mode: 16 kHz PCM audio, 1 fps camera frames, and 4 live audit function calls |
| [`App/SolarScreeningService.swift#L104-L110`](App/SolarScreeningService.swift#L104-L110) | iOS 27 | Cloud Function + `ai.generativeModel(..., tools: [.googleMaps()])` + offline math | 3-tier rooftop solar screening producing ASHRAE `ECM-PV` |
| [`App/CloudComplianceService.swift#L235-L287`](App/CloudComplianceService.swift#L235-L287) | iOS 27 | `agentPlatformAI` / `firebaseAI.generativeModel` | Walkthrough video + meter & nameplate snapshot Cross-Check (`ONLY_IN_CLOUD`) |
| [`App/CloudComplianceService.swift#L422`](App/CloudComplianceService.swift#L422) | iOS 27 | `firebaseAI.generativeModel` | Multi-page LADWP & SoCalGas PDF Service Account extraction (`ONLY_IN_CLOUD`) |
| [`App/CloudComplianceService.swift#L493`](App/CloudComplianceService.swift#L493) | iOS 27 | `firebaseAI.templateGenerativeModel()` | Server Prompt Template DQC remediation (`prompts/ebewe-espm-dqc-audit-v1.md`) |
| [`App/CloudComplianceService.swift#L730`](App/CloudComplianceService.swift#L730) | iOS 27 | `firebaseAI.generativeModel(..., tools: [.googleMaps()])` | Maps Grounding site verification (`ONLY_IN_CLOUD`) |
| [`App/CloudComplianceService.swift#L908`](App/CloudComplianceService.swift#L908) | iOS 27 | `firebaseAI.generativeModel` | ASHRAE Level II ECM synthesis preserving `ECM-PV` (`ONLY_IN_CLOUD`) |
| [`App/CloudComplianceService.swift#L1013`](App/CloudComplianceService.swift#L1013) | iOS 27 | `firebaseAI.generativeModel` (Code Execution) | Python code execution verification for ASHRAE payback math (`ONLY_IN_CLOUD`) |
| [`web/src/services/hybridAI.ts#L42`](web/src/services/hybridAI.ts#L42) | Chrome Web | `getAI(app, { backend: new GoogleAIBackend(), useLimitedUseAppCheckTokens: true })` | Shared limited-use App Check client |
| [`web/src/services/hybridAI.ts#L106`](web/src/services/hybridAI.ts#L106) | Chrome Web | `getGenerativeModel(ai, { mode: InferenceMode })` (`streamExecutiveBrief`) | Streaming Chrome Gemini Nano brief (`PREFER_ON_DEVICE` / `PREFER_IN_CLOUD` / `ONLY_ON_DEVICE`) reading `response.inferenceSource === InferenceSource.ON_DEVICE` |
| [`web/src/services/hybridAI.ts#L231`](web/src/services/hybridAI.ts#L231) | Chrome Web | `getGenerativeModel(ai, { mode, inCloudParams, onDeviceParams })` | Hybrid chiller nameplate extraction using `responseSchema` (cloud) and `responseConstraint` (on-device Nano) |

### Key Architectural Pattern (Firebase iOS SDK 13.1.1 + Web SDK 13.4.0)

- **Bridging the `LanguageModelSession` Multimodal Gap:** In Firebase iOS SDK 13.1.1, `GeminiTranscriptTranslator` rejects iOS 27 `Attachment` image segments inside `LanguageModelSession`. Wattwalk handles image inspection cleanly by pairing on-device Vision OCR + `SystemLanguageModel.default` offline, then escalating obscured or glared meter and equipment nameplates to `firebaseAI.generativeModel` (`InlineDataPart`) when back on Wi-Fi, while sharing pure `FoundationModels.Tool` calling identically across `SystemLanguageModel.default` and `firebaseAI.geminiLanguageModel(name:)`.
- **Two Offline-to-Cloud Capture Modes:** Sub-meter and equipment plate captures queue on-device Vision guesses locally when disconnected (`QUEUED`), then automatically batch-upgrade in the cloud (`CLOUD UPGRADED`) when Wi-Fi returns. Live Ladder Mode uses `LiveSession` (`gemini-3.1-flash-live-preview` with automatic fallback) for hands-free voice, 1 fps video, and barge-in tool calls when online.

## Why Hybrid AI Here

- **Basement Connectivity Boundary (`PREFER_ON_DEVICE`):** Commercial utility rooms sit in 1970s subterranean concrete vaults with zero cellular signal. `Apple Vision` + `SystemLanguageModel.default` read meter plates and lobby schedules offline at `$0`, queuing ambiguous reads for cloud upgrade when signal returns.
- **Tenant Privacy Gate (`ONLY_ON_DEVICE`):** [`App/PrivacyRedactor.swift`](App/PrivacyRedactor.swift) has zero Firebase AI or Storage imports. Deterministic regex scrubbing removes tenant names, phone numbers, emails, and account digits before `SystemLanguageModel.default` summarizes lease disclosure clauses, logging `0` bytes of raw PII sent to cloud.
- **Multimodal Cloud & Governance (`ONLY_IN_CLOUD`):** [`App/CloudComplianceService.swift`](App/CloudComplianceService.swift) uses `gemini-4-neon` for walkthrough video/snapshot reconciliation, 6-page LADWP/SoCalGas PDF Service Account parsing (`40x` CT multipliers, `SMALL + LARGE` water dials, `LASAN` Sewer/Fire exclusion), and Server Prompt Template DQC remediation.

## Pre-Existing Work vs. Built Nov 27-30, 2026

- **Pre-existing context:** Prior Wattwalk commercial audit product specs (including the LA EBEWE Phase II A/RCx checklist structure, equipment nameplate field vocabulary, glare-banner quick-fix flow, and continuous voice-walk concept) plus an initial `HybridAI` scaffold created on Nov 27, 2026.
- **Built during #BuildHybridAI 2026 (Nov 27-30, 2026):** The complete standalone iOS 27 SwiftUI app (`App/`), 4-step LA EBEWE Phase I + Phase II ASHRAE Standard 211 domain engine, `T -> 999` ID normalizer, LAMC Table 91.9708.2 Phase II due-date lookup, 10 exemption pathways, 17-rule `LA-*`/`PM-*` validator, `ONLY_ON_DEVICE` regex-first `PrivacyRedactor` + append-only `PrivacyReceipt` log, native Apple `RoomPlan` LiDAR Shoelace spatial measurement + `gemini-4-neon` conditioned-area classification, on-device Speech voice dictation + live equipment/water/RCx inventory + Before-You-Leave 12-point A/RCx completeness gate, `gemini-4-neon` Walkthrough Video/Snapshot Cross-Check, multi-page LADWP/SoCalGas PDF parser, deterministic ASHRAE 211 90-100% end-use reconciliation + `gemini-4-neon` ECM & Guideline 0.2 RCx financial synthesizer, Server Prompt Template DQC remediation, 3-page Auditor Compliance Dossier PDF + in-app `PDFKit` preview + full ESPM v27.0 XML + DOE BuildingSync v2.5 XML exporter, Firestore offline persistence + `NWPathMonitor` Wi-Fi queue, security rules, and Chrome Gemini Nano 4 `/judge` web companion.

## Run It

Requirements: Xcode 27.2+, iOS 27.0, [XcodeGen](https://github.com/yonaskolb/XcodeGen), and Node 20+ (for `web/`).

1. Create a Firebase project, enable **Firebase AI Logic (Gemini Developer API)**, **App Check** (App Attest + Debug), **Anonymous Auth**, **Firestore**, **Remote Config**, and **Storage**.
2. Download your iOS `GoogleService-Info.plist` into `Config/GoogleService-Info.plist` (git-ignored).
3. Run `xcodegen generate`, open `WattwalkHybrid.xcodeproj`, and run the `Wattwalk` scheme. On first Debug launch, copy the App Check debug token from the Xcode console and register it in Firebase Console -> App Check -> Apps -> Manage debug tokens.
4. For the web companion, copy `web/.env.example` to `web/.env.local`, fill in your Firebase Web App + reCAPTCHA v3 keys, and run `cd web && npm install && npm run dev`.

## License

GNU Affero General Public License v3.0 (`AGPL-3.0`). See [`LICENSE`](LICENSE).
