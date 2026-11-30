# Wattwalk: Hybrid AI for Los Angeles Commercial Energy Audits

| Verification Surface | Status & Link |
| --- | --- |
| **YouTube Demo Video (<= 3 min)** | `https://youtu.be/NKTUgWSfHSM` (`2:46` physical iPhone + Chrome `/judge` recording) |
| **Live Chrome `/judge` Companion** | `https://judge.wattwalk.co` (Firebase Hosting mirror: `https://wattwalk-judge.web.app`) |
| **TestFlight Public Link (iOS 27)** | `https://testflight.apple.com/join/gKQfgFSs` (Build `1.0.0 (3)`, `Hackathon Judges` group) |
| **Open-Source License** | GNU AGPL-3.0 ([`LICENSE`](LICENSE), Copyright 2026 Omer Bese) |
| **Verified Test Suite** | `35/35 XCTest` across 7 suites (`WattwalkTests`) + `web` TypeScript build (`tsc -b && vite build`) |
| **Firebase AI Logic Evidence** | Full capability catalog in [`docs/FIREBASE_AI_LOGIC_USAGE.md`](docs/FIREBASE_AI_LOGIC_USAGE.md) |

Wattwalk is a native iOS 27 field compliance app paired with a Chrome `/judge` desktop filing desk built for **#BuildHybridAI 2026**. It pairs on-device Apple Foundation Models and Chrome Gemini Nano with Gemini 4 and Gemini Live through **Firebase AI Logic** so building owners and commercial energy auditors can complete Los Angeles **EBEWE** Phase I benchmarking and Phase II ASHRAE Level II audits offline in subterranean concrete basements without sending tenant lease PII to the cloud.

## Why Wattwalk: LA EBEWE audits, self-audits, and why hybrid AI is mandatory

Commercial building compliance in Los Angeles is not a theoretical workflow. It is governed by municipal code (`LAMC 91.9701-91.9712`), strict statutory penalties, and physical job-site constraints that break cloud-only mobile apps.

- **Municipal regulatory reality:** LA EBEWE covers **11,498** commercial and multifamily buildings (`>= 20,000 sq ft` California Building Code GFA, `550.2M sq ft` total, ~1975 median build year). Every year before **June 1**, covered buildings must file Phase I benchmarking and pay the `$64.66` LADBS registration fee (`$61` base plus `6%` surcharge) or face a flat `$202` fine that jumps 250% to `$707` after 30 days, plus `12%/yr` interest and **LADBS building permit holds**.
- **Immediate December 1, 2026 Phase II deadline and AB 802 carve-out:** Five-year Phase II ASHRAE Standard 211 Level II Audits and Guideline 0.2 Retro-Commissioning (A/RCx) come due on **December 1, 2026** for LADBS Building IDs ending in `0` or `1` (matching our demo building `Wilshire Plaza Tower`, `999000000021`). In 2026, the California Energy Commission (CEC) also stopped accepting statewide AB 802 filings inside LA City limits, making exact LA City vs. West Hollywood or Beverly Hills jurisdiction checks mandatory before filing.
- **Why self-audits matter:** LADBS Phase I annual benchmarking and all **10 exemption pathways** require **zero Professional Engineer (PE) stamp**. Building owners and property managers can legally self-audit and self-file rather than paying turnkey consultants `$375-$495+/building/year` to transcribe basement utility meters and LADWP PDF bills into EPA ENERGY STAR Portfolio Manager (ESPM). When the 5-year Phase II A/RCx cycle arrives, certified auditors inherit the exact same structured field ledger (HVAC equipment plates, RoomPlan LiDAR spatial zones, water fixtures, RCx issues, ASHRAE 211 ECMs, BuildingSync v2.5 XML, and the 3-page Compliance Dossier PDF) instead of restarting on clipboards.

Three physical and legal walls make hybrid AI mandatory here:

1. **Subterranean concrete dead zones (`PREFER_ON_DEVICE`):** 1970s Los Angeles mechanical rooms, electric switchgear vaults, and underground parking garages block cellular reception. Apple Vision OCR + `SystemLanguageModel.default` read meter plates, equipment nameplates, and lobby signage offline at `$0` and queue glared or low-confidence reads for automatic cloud upgrade once Wi-Fi returns.
2. **Commercial tenant lease PII wall (`ONLY_ON_DEVICE`):** Lease utility-disclosure clauses and SoCalGas CISR authorizations contain tenant names, phone numbers, emails, and account digits that property owners cannot upload to external clouds. [`App/PrivacyRedactor.swift`](App/PrivacyRedactor.swift) imports zero Firebase modules, scrubs PII with deterministic regex before local `SystemLanguageModel.default` summarization, and records `bytesSentToCloud = 0` into append-only Firestore receipts validated by [`firestore.rules`](firestore.rules#L19-L35).
3. **Heavy multimodal and grounded compliance (`ONLY_IN_CLOUD`):** Parsing 6-page multi-Service-Account LADWP and SoCalGas PDFs (`40x` CT multipliers, `SMALL + LARGE` compound water dials summed in `HCF = ccf`, `LASAN` Sewer/Fire exclusions), reconciling walkthrough videos against field inventories, running hands-free rooftop Live Ladder Mode, grounding LA jurisdiction and rebates with Google Maps/Search, and verifying ASHRAE payback math with Python Code Execution exceed local model modality and context limits.

## Architecture and hybrid routing

```mermaid
flowchart LR
    subgraph ios["iOS 27 Field App (SwiftUI + On-Device AI)"]
        vision["Apple Vision OCR + ROI Crop"]
        afm["Apple Foundation Models (SystemLanguageModel.default)"]
        pii["PrivacyRedactor (ONLY_ON_DEVICE, 0B PII, Zero Firebase Imports)"]
        sensors["RoomPlan LiDAR + On-Device Speech"]
    end

    queue["NWPathMonitor Offline Queue (BenchmarkStore.processWiFiQueue)"]

    subgraph firebase["Firebase AI Logic Cloud (iOS SDK 13.1.1 + App Check)"]
        appcheck["App Check (App Attest / Debug + useLimitedUseAppCheckTokens)"]
        rc["Remote Config (gemini-4-neon to gemini-4-hydrogen fallback)"]
        gemini["Gemini 4 Multimodal, Tools, Maps/Search Grounding, Python Code Exec"]
        live["Gemini Live API (LiveSession 16kHz PCM + 1fps Video + 4 Tools)"]
        tpl["Server Prompt Template (ebewe-espm-dqc-audit-v1 + In-Repo Fallback)"]
        solar["Gen 2 Cloud Function (screenRooftopSolar, consume: true)"]
        store["Cloud Firestore (100MB Offline Cache + Append-Only privacyReceipts)"]
    end

    subgraph web["Chrome Desktop /judge Companion (Web SDK 13.4.0)"]
        wac["ReCaptchaEnterpriseProvider + useLimitedUseAppCheckTokens"]
        nano["firebase/ai InferenceMode.PREFER_ON_DEVICE (Chrome Gemini Nano Multimodal)"]
        export["ESPM CSV/TSV + BuildingSync XML + Governance About Card"]
    end

    vision --> afm
    afm --> queue
    sensors --> queue
    pii -.->|"0B Raw PII Receipt Only"| store
    queue --> appcheck
    appcheck --> gemini
    appcheck --> live
    appcheck --> tpl
    appcheck --> solar
    rc --> gemini
    rc --> live
    gemini --> store
    live --> store
    solar --> store
    store <--> wac
    wac --> nano
    nano --> export
```

## Per-feature hybrid routing policy

| Policy Mode | Features and Surfaces | On-Device vs. Cloud Execution and Resilience |
| --- | --- | --- |
| **`ONLY_ON_DEVICE`** | Tenant lease & CISR PII redaction ([`App/PrivacyRedactor.swift`](App/PrivacyRedactor.swift)), deterministic 17-check DQC engine ([`App/EBEWERulesEngine.swift`](App/EBEWERulesEngine.swift)), RoomPlan Shoelace area math, and Chrome `/judge` strict local brief option | Zero cloud imports in `PrivacyRedactor.swift`. Deterministic regex strips names, phones, emails, and account digits before `SystemLanguageModel.default` runs at `$0`. Only `bytesSentToCloud == 0` receipts sync to Firestore. |
| **`PREFER_ON_DEVICE`** | Basement meter plates, chiller/RTU nameplates, lobby hours ([`App/HybridAI.swift`](App/HybridAI.swift)), Hybrid Field Copilot ([`App/HybridFieldTools.swift`](App/HybridFieldTools.swift)), and Chrome `/judge` Executive Brief + Chiller Plate verifier ([`web/src/services/hybridAI.ts`](web/src/services/hybridAI.ts)) | Runs on Apple `SystemLanguageModel.default` (iOS) or Chrome Gemini Nano (Web) at `$0`. Captures below Remote Config `local_confidence_threshold` (`82`) or flagged for glare queue locally when offline and auto-upgrade via Gemini Vision ROI on Wi-Fi. |
| **`PREFER_IN_CLOUD`** | Tier A Rooftop Solar Screening ([`App/SolarScreeningService.swift`](App/SolarScreeningService.swift)), Hybrid Field Copilot when the auditor selects cloud reasoning ([`App/HybridFieldTools.swift`](App/HybridFieldTools.swift#L262-L309)), and Chrome `/judge` cloud toggle ([`web/src/services/hybridAI.ts`](web/src/services/hybridAI.ts#L63-L64)) | Uses the App-Check-enforced `screenRooftopSolar` Cloud Function or `gemini-4-neon` (with `gemini-4-hydrogen` fallback) while online, degrading to Tier B Google Maps Grounding, on-device Apple FM, or `$0` deterministic LA PV / local tool output offline. |
| **`ONLY_IN_CLOUD`** | Walkthrough video + snapshot Cross-Check, 6-page LADWP/SoCalGas PDF parser, Server Prompt Template DQC remediation, RoomPlan spatial conditioning classification, Google Maps & Search Grounding, ASHRAE ECM synthesis, Python Code Execution ([`App/CloudComplianceService.swift`](App/CloudComplianceService.swift)), and Live Ladder Mode ([`App/LiveLadderSessionService.swift`](App/LiveLadderSessionService.swift)) | All cloud clients enforce `useLimitedUseAppCheckTokens: true` (`AppAttest` on iOS, `ReCaptchaEnterpriseProvider` on Web), pull model IDs from Remote Config (`gemini-4-neon`, `gemini-3.1-flash-live-preview`), and automatically fall back to free-tier `gemini-4-hydrogen` (or `gemini-2.5-flash-native-audio-preview-12-2025` for Live) if billing or quota is unavailable. |

**Technical note on iOS 27 hybrid architecture:** On iOS 27 with Firebase iOS SDK `13.1.1`, Wattwalk implements the WWDC 2026 native Apple Foundation Models adapter (`SystemLanguageModel.default` paired with `firebaseAI.geminiLanguageModel(name:)` inside Apple's `LanguageModelSession`, per Firebase's `apple-foundation-models-framework/get-started` guide and the Nov 12 Build Session) rather than the older experimental `HybridModel` wrapper, while routing multimodal image upgrades through `firebaseAI.generativeModel` (`InlineDataPart` + Vision ROI crop) because `GeminiTranscriptTranslator` does not accept image `Attachment` segments inside `LanguageModelSession`.

## Verified Firebase AI Logic and hybrid call sites

Every call site below maps directly to the current source tree (see [`docs/FIREBASE_AI_LOGIC_USAGE.md`](docs/FIREBASE_AI_LOGIC_USAGE.md) for the complete capability and test-proof matrix):

| File and Line | Platform | API and Routing Mode | Purpose |
| --- | --- | --- | --- |
| [`App/WattwalkApp.swift#L52`](App/WattwalkApp.swift#L52), [`#L54`](App/WattwalkApp.swift#L54) | iOS 27 | `AppCheck.setAppCheckProviderFactory(...)` | Registers Debug provider in `#if DEBUG` and `AppAttestProvider` (with `DeviceCheckProvider` fallback) in Release strictly before `FirebaseApp.configure()`. |
| [`App/PrivacyRedactor.swift#L52`](App/PrivacyRedactor.swift#L52), [`#L56-L59`](App/PrivacyRedactor.swift#L56-L59) | iOS 27 | `SystemLanguageModel.default` + `LanguageModelSession` (`ONLY_ON_DEVICE`) | Strictly on-device lease/CISR compliance summarization after deterministic regex PII scrubbing (`0` Firebase imports, `0B` raw PII to cloud). |
| [`App/HybridAI.swift#L17`](App/HybridAI.swift#L17) | iOS 27 | `FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true)` | Replay-protected Firebase AI Logic client shared across iOS hybrid routing. |
| [`App/HybridAI.swift#L134`](App/HybridAI.swift#L134), [`#L189-L192`](App/HybridAI.swift#L189-L192), [`#L446-L449`](App/HybridAI.swift#L446-L449), [`#L565-L568`](App/HybridAI.swift#L565-L568) | iOS 27 | `SystemLanguageModel.default` + `LanguageModelSession` (`PREFER_ON_DEVICE`) | On-device `$0` extraction for basement meter plates, lobby/Property Use Details, and HVAC equipment nameplates. |
| [`App/HybridAI.swift#L366`](App/HybridAI.swift#L366) | iOS 27 | `firebaseAI.generativeModel` (`cloudScanMeterPlate`) | Cloud multimodal Vision ROI upgrade for scratched or low-confidence meter plates (`gemini-4-neon` with `gemini-4-hydrogen` fallback). |
| [`App/HybridAI.swift#L479`](App/HybridAI.swift#L479) | iOS 27 | `firebaseAI.geminiLanguageModel(name:)` inside `LanguageModelSession` | Cloud fallback for lobby operating hours and EPA ESPM Property Use Details (`PREFER_ON_DEVICE`). |
| [`App/HybridAI.swift#L778`](App/HybridAI.swift#L778) | iOS 27 | `firebaseAI.generativeModel` (`cloudScanEquipmentPlate`) | Cloud multimodal Vision ROI upgrade for glared chiller and RTU nameplates (`gemini-4-neon` with `gemini-4-hydrogen` fallback). |
| [`App/HybridFieldTools.swift#L224-L228`](App/HybridFieldTools.swift#L224-L228) | iOS 27 | `LanguageModelSession(model: SystemLanguageModel.default, tools:)` | On-device `$0` streaming Field Copilot executing 3 shared `FoundationModels.Tool` implementations. |
| [`App/HybridFieldTools.swift#L273-L278`](App/HybridFieldTools.swift#L273-L278) | iOS 27 | `firebaseAI.geminiLanguageModel(name:)` inside `LanguageModelSession(model:tools:)` | Cloud streaming Field Copilot sharing the exact same 3 `FoundationModels.Tool` definitions over non-PII `FieldAuditToolContext`. |
| [`App/LiveLadderSessionService.swift#L117`](App/LiveLadderSessionService.swift#L117), [`#L125`](App/LiveLadderSessionService.swift#L125) | iOS 27 | Limited-use client + `ai.liveModel(modelName:)` (`LiveSession`) | Hands-free Live Ladder Mode: 16 kHz PCM audio, 1 fps 768 px camera frames, barge-in playback, and 4 live audit function calls. |
| [`App/SolarScreeningService.swift#L43`](App/SolarScreeningService.swift#L43), [`#L95`](App/SolarScreeningService.swift#L95), [`#L104`](App/SolarScreeningService.swift#L104) | iOS 27 | `AppCheck.appCheck().limitedUseToken()` + limited-use client + `tools: [.googleMaps()]` | 3-tier rooftop solar screening (Tier A Cloud Function -> Tier B Google Maps Grounding -> Tier C `$0` offline LA PV) producing `ECM-PV`. |
| [`App/CloudComplianceService.swift#L21`](App/CloudComplianceService.swift#L21), [`#L25`](App/CloudComplianceService.swift#L25) | iOS 27 | `.googleAI()` + `.agentPlatform(location: "global")` (`useLimitedUseAppCheckTokens: true`) | Dual replay-protected Firebase AI Logic clients for inline payloads and large Cloud Storage `FileDataPart` uploads. |
| [`App/CloudComplianceService.swift#L236-L288`](App/CloudComplianceService.swift#L236-L288) | iOS 27 | `agentPlatformAI` / `firebaseAI.generativeModel` (`ONLY_IN_CLOUD`) | Walkthrough video + snapshot Cross-Check (Storage `FileDataPart`, 20-keyframe fallback, or inline MP4 + 5 sharp 1080p keyframes). |
| [`App/CloudComplianceService.swift#L432`](App/CloudComplianceService.swift#L432), [`#L447`](App/CloudComplianceService.swift#L447) | iOS 27 | `ai.generativeModel` + inline `googleAI` fallback (`ONLY_IN_CLOUD`) | Multi-page LADWP & SoCalGas PDF extraction (`40x` CT multipliers, `SMALL + LARGE` water dials, `LASAN` Sewer/Fire exclusion). |
| [`App/CloudComplianceService.swift#L521`](App/CloudComplianceService.swift#L521), [`#L554`](App/CloudComplianceService.swift#L554) | iOS 27 | `firebaseAI.templateGenerativeModel()` + in-repo prompt fallback | Server Prompt Template DQC remediation (`ebewe-espm-dqc-audit-v1`) with automatic fallback to [`App/Prompts.swift#L100`](App/Prompts.swift#L100). |
| [`App/CloudComplianceService.swift#L683`](App/CloudComplianceService.swift#L683) | iOS 27 | `firebaseAI.generativeModel` (`classifySpatialZonesWithGemini`) | Multimodal HVAC conditioning classification anchored on RoomPlan LiDAR and CBC zone square footages. |
| [`App/CloudComplianceService.swift#L752`](App/CloudComplianceService.swift#L752) | iOS 27 | `firebaseAI.generativeModel(..., tools: [.googleMaps()])` | Google Maps Grounding LA City vs. West Hollywood jurisdiction and site verification (`SOURCES FROM GOOGLE MAPS` UI). |
| [`App/CloudComplianceService.swift#L818`](App/CloudComplianceService.swift#L818) | iOS 27 | `firebaseAI.generativeModel(..., tools: [.googleSearch()])` | Google Search Grounding equipment specs & LADWP/SoCalGas rebates (`WKWebView` `searchEntryPoint.renderedContent` UI). |
| [`App/CloudComplianceService.swift#L943`](App/CloudComplianceService.swift#L943) | iOS 27 | `firebaseAI.generativeModel` (`ThinkingConfig(thinkingLevel: .high, includeThoughts: true)`) | ASHRAE Level II ECM & Guideline 0.2 RCx financial synthesis preserving `ECM-PV`. |
| [`App/CloudComplianceService.swift#L1048`](App/CloudComplianceService.swift#L1048) | iOS 27 | `firebaseAI.generativeModel(..., tools: [.codeExecution()])` | Python sandbox verification of Site EUI, blended simple payback, 10-year NPV, and LA EBEWE GHG reductions. |
| [`functions/index.js#L31`](functions/index.js#L31) | Cloud Functions Gen 2 | `getAppCheck().verifyToken(appCheckToken, { consume: true })` | Single-use App Check token verification protecting the server-side Google Solar API proxy (`screenRooftopSolar`). |
| [`web/src/services/firebase.ts#L71-L74`](web/src/services/firebase.ts#L71-L74) | Chrome Web | `initializeAppCheck(app, { provider: new ReCaptchaEnterpriseProvider(...) })` | Production web App Check with localhost-only debug token guard. |
| [`web/src/services/hybridAI.ts#L51`](web/src/services/hybridAI.ts#L51) | Chrome Web | `getAI(app, { backend: new GoogleAIBackend(), useLimitedUseAppCheckTokens: true })` | Shared limited-use App Check client for Chrome `/judge`. |
| [`web/src/services/hybridAI.ts#L127`](web/src/services/hybridAI.ts#L127) | Chrome Web | `getGenerativeModel(ai, { mode: sdkMode, inCloudParams })` (`generateExecutiveBrief`) | Streaming Executive Brief (`PREFER_ON_DEVICE` / `PREFER_IN_CLOUD` / `ONLY_ON_DEVICE`) reading `response.inferenceSource === InferenceSource.ON_DEVICE` ([`#L150`](web/src/services/hybridAI.ts#L150)). |
| [`web/src/services/hybridAI.ts#L264`](web/src/services/hybridAI.ts#L264) | Chrome Web | `getGenerativeModel(ai, { mode, inCloudParams, onDeviceParams })` (`inspectSampleNameplateHybrid`) | Multimodal chiller nameplate JSON extraction pairing cloud `responseSchema` with on-device Nano `responseConstraint` ([`#L313`](web/src/services/hybridAI.ts#L313)). |

## Try it without an iPhone or Firebase keys (judge fast path)

### Path 1: Instant Chrome Web (30 seconds, zero install)

1. Open `https://judge.wattwalk.co` (or mirror `https://wattwalk-judge.web.app`) in Chrome Desktop.
2. For local on-device Chrome Gemini Nano inference, enable two flags at `chrome://flags` and relaunch Chrome:
   - `"Gemma 4 for Built-in AI"`
   - `#prompt-api-for-gemini-nano-multimodal-input`
3. Click **Generate Executive Brief** (`PREFER_ON_DEVICE` -> `ON_DEVICE · Chrome Gemini Nano ($0)`, or automatic `gemini-4-neon` / `gemini-4-hydrogen` cloud fallback on browsers without Nano), click **Verify Chiller Plate** for multimodal JSON extraction, and inspect live Firestore telemetry, ESPM CSV/TSV exports, and the Governance & Open-Source About card.

### Path 2: Physical iPhone via TestFlight (2 minutes, Build `1.0.0 (3)`)

Install Build `1.0.0 (3)` from `https://testflight.apple.com/join/gKQfgFSs` and walk through all 6 steps on `Wilshire Plaza Tower` (`T00021` -> `999000000021`, `84,500` CBC sq ft):

1. **Step 1 Intake, Maps Grounding, Solar & LiDAR:** Launch `Wilshire Plaza Tower`, run **Verify Site with Google Maps** (`SOURCES FROM GOOGLE MAPS` LA City vs. West Hollywood check), run **Screen Rooftop Solar** (`ECM-PV`), and inspect the RoomPlan LiDAR Spatial Bar (parking carve-out from CBC to ESPM GFA).
2. **Step 2 Offline Basement (enable Airplane Mode):** Scan the sample LADWP electric meter (`PM00209-00042119`, `On-Device · Apple FM · $0`), scan the glared RTU nameplate (drops below Remote Config threshold `82` and marks `QUEUED`), and run **Ask Field Copilot** (`FoundationModels.Tool` streaming offline at `$0`).
3. **Step 2B Tenant Lease Privacy Wall (still in Airplane Mode):** Load the sample lease with PII, tap **Redact Strictly On-Device**, and inspect **Privacy Receipts** (`0B Raw PII to Cloud`, `LOCAL CACHE`).
4. **Step 2 Reconnect, Live Ladder, Rebates & Walkthrough Cross-Check (disable Airplane Mode):** Watch the glared RTU plate auto-upgrade (`CLOUD UPGRADED`) and `CLOUD SYNCED`, launch **Live Ladder Mode** (`log_equipment`, `flag_rcx_issue` via Gemini Live audio/camera), run Step 2D **Check LADWP Rebates** (`WKWebView` Google Search Suggestions), and run Step 2C **Walkthrough Cross-Check** (MP4 + snapshots -> `MM:SS` timestamp cue + 1-tap fix).
5. **Step 3 Bills, 17-Check DQC, Server Template & Python Math:** Load **Sample 6-Page PDF** (`40x` CT multiplier, `SMALL + LARGE` compound water dials in `HCF = ccf`, `LASAN` Sewer/Fire exclusion), review the **17 deterministic checks across 15 `LA-*`/`PM-*` rule codes** catching the July gap, run Server Prompt Template DQC remediation, and verify ASHRAE payback math with Python Code Execution.
6. **Step 4 Export & 3-Gate Filing:** Preview and share the 3-page Compliance Dossier PDF alongside ESPM Property CSV, 1-tap meter TSV grids, ESPM v27.0 XML, and DOE BuildingSync v2.5 XML.

### Path 3: Local clone (zero Firebase credentials required)

Both iOS and Web run in local offline demo mode out of the box with zero Firebase config files:

- **Web preview:** `cd web && npm install && npm run dev` boots immediately against `IMMUTABLE_DEMO_BUILDING` (`Wilshire Plaza Tower`) without `web/.env.local`.
- **iOS Simulator:** `xcodegen generate` and running the `Wattwalk` scheme (or `WattwalkTests`, `35/35` passing) works without `Config/GoogleService-Info.plist`; on-device rules, Vision OCR, demo fixtures, PDF/XML exports, and `PrivacyRedactor` all operate standalone.

## Technology stack and version matrix

| Layer | Technology and Verified Version |
| --- | --- |
| **iOS App** | Swift 6.0, SwiftUI, iOS 27.0 (`project.yml`), Apple `FoundationModels` (`SystemLanguageModel.default`, `LanguageModelSession`, `FoundationModels.Tool`), `Vision`, `RoomPlan`, `Speech`, `PDFKit`, `WebKit` (`WKWebView`), `Network` (`NWPathMonitor`) |
| **Firebase iOS SDK** | `13.1.1` (`FirebaseCore`, `FirebaseAILogic`, `FirebaseAppCheck`, `FirebaseRemoteConfig`, `FirebaseFirestore`, `FirebaseAuth`, `FirebaseStorage`) |
| **Web Companion (`/judge`)** | React `19.0.0`, TypeScript `5.7.2`, Vite `6.0.0`, Tailwind CSS `4.1.0`, Firebase JS SDK `13.4.0` (`firebase/ai`, `firebase/app-check`, `firebase/firestore`, `firebase/remote-config`, `firebase/auth`) |
| **Cloud Backend** | Firebase Cloud Functions Gen 2 (`firebase-functions` `6.2.0`, `firebase-admin` `13.0.0`, Node 22), Cloud Firestore, Cloud Storage, Firebase Hosting + Cloudflare Pages |
| **AI Models** | On-device: Apple `SystemLanguageModel.default` (iOS) and Chrome Gemini Nano (Web). Cloud: `gemini-4-neon` with automatic free-tier `gemini-4-hydrogen` fallback, plus `gemini-3.1-flash-live-preview` (with `gemini-2.5-flash-native-audio-preview-12-2025` fallback) for Live Ladder Mode |
| **Security & Governance** | App Check (`AppAttestProvider` + `DeviceCheckProvider` on iOS, `ReCaptchaEnterpriseProvider` on Web, `useLimitedUseAppCheckTokens: true`, single-use `consume: true` verification in `functions/index.js`), append-only `privacyReceipts` Firestore rules (`bytesSentToCloud == 0`) |

## Repository map and single-truth counts

- **Domain validation:** `17` deterministic checks across `15` `LA-*`/`PM-*` rule codes (`PM-GAP-01` checks both billing gaps and overlaps; `PM-OUT-01` checks both electric EUI and water WUI outliers), `10` LADBS exemption pathways, and a 12-point Before-You-Leave A/RCx completeness gate.
- **Automated tests:** `35/35` passing XCTests across 7 suites (`SmokeTests` 1, `EBEWERulesEngineTests` 10, `ASHRAEAndSpatialTests` 7, `Track1CaptureTests` 5, `Track2HybridToolsTests` 4, `Track3LiveLadderTests` 5, `Track4SolarScreeningTests` 3) plus physical-device `UITests/WattwalkPhysicalE2EUITests.swift` and clean `web` TypeScript/Vite builds.

```text
wattwalk-hybrid/
├── App/                           # iOS 27 SwiftUI app, HybridAI, PrivacyRedactor, Live Ladder, Solar, CloudCompliance, RoomPlan, ASHRAE 211, ESPM/PDF exporters
├── Config/                        # GoogleService-Info.example.plist template and App Attest entitlements
├── Tests/                         # 35 XCTest unit tests across 7 suites (WattwalkTests)
├── UITests/                       # Physical iPhone end-to-end UI tests (WattwalkPhysicalE2EUITests)
├── docs/
│   ├── DEVPOST.md                 # Devpost submission copy and <= 2:52 video beat sheet
│   ├── FIREBASE_AI_LOGIC_USAGE.md # Capability-by-capability Firebase AI Logic evidence catalog
│   ├── SECURITY.md                # App Check, ONLY_ON_DEVICE PII wall, and rules specification
│   ├── TEST-MATRIX.md             # Simulator, physical iPhone, Cloud Function, and Web verification matrix
│   └── research/
│       └── LA_EBEWE_PHASE_I_AUTOMATION.md  # LA municipal LAMC 91.9701-91.9712 regulatory reference
├── functions/                     # Gen 2 App-Check-protected Google Solar API proxy (index.js, README.md)
├── prompts/                       # Firebase AI Logic Server Prompt Template (ebewe-espm-dqc-audit-v1.md, README.md)
├── web/                           # Chrome /judge desktop companion (React + Vite + Firebase JS 13.4.0, README.md)
├── AGENTS.md                      # Public contributor and build guide
├── LICENSE                        # GNU AGPL-3.0 (Copyright 2026 Omer Bese)
├── project.yml                    # XcodeGen specification generating WattwalkHybrid.xcodeproj
├── firebase.json                  # Firestore, Storage, Remote Config, Functions, and Hosting config
├── firestore.rules                # Auth-gated buildings and append-only 0B-PII privacyReceipts rules
├── firestore.indexes.json         # Firestore index definitions
├── storage.rules                  # Owner-scoped <50 MB walkthrough video and bill PDF rules
└── remoteconfig.template.json     # Remote Config defaults (cloud_model_name, live_model_name, threshold 82)
```

## Run it (reproducible setup)

Requirements: Xcode 27.2+, iOS 27.0 SDK, [XcodeGen](https://github.com/yonaskolb/XcodeGen), Node 22+, and the Firebase CLI (`firebase-tools`).

1. **Initialize Firebase AI Logic in your project (prevents `PERMISSION_DENIED`):**
   ```bash
   firebase use <your-project-id>
   npx -y firebase-tools@latest init ailogic
   ```
   In Firebase Console for `<your-project-id>`, enable **App Check** (App Attest + Debug on iOS; reCAPTCHA Enterprise on Web), **Anonymous Auth**, **Firestore**, **Remote Config**, and **Storage**.
2. **Update project-specific config files for your own deployment:**
   - [`remoteconfig.template.json#L19`](remoteconfig.template.json#L19): update `solar_function_url` to `https://us-central1-<your-project-id>.cloudfunctions.net/screenRooftopSolar` (or leave empty to use Tier B Google Maps Grounding + Tier C offline LA PV math).
   - [`firebase.json#L11-L42`](firebase.json#L11-L42): update `hosting[].site` entries to your own Firebase Hosting site ID before deploying Hosting.
   - [`project.yml#L10`](project.yml#L10): replace `DEVELOPMENT_TEAM` with your Apple Developer Team ID before running on a physical iPhone.
3. **Deploy rules, Remote Config, and optional backend extras:**
   ```bash
   firebase deploy --only firestore:rules,storage,remoteconfig --project <your-project-id>
   ```
   - *Optional Server Prompt Template:* provision [`prompts/ebewe-espm-dqc-audit-v1.md`](prompts/ebewe-espm-dqc-audit-v1.md) in Firebase Console -> AI Logic -> Prompt Templates (see [`prompts/README.md`](prompts/README.md); if skipped, iOS falls back automatically to [`App/Prompts.swift#L100`](App/Prompts.swift#L100)).
   - *Optional Tier A Solar Function:* follow [`functions/README.md`](functions/README.md) to set `GOOGLE_SOLAR_API_KEY` and deploy `screenRooftopSolar` (if skipped, `SolarScreeningService` automatically falls back to Tier B Google Maps Grounding and Tier C offline LA PV math).
4. **Configure iOS and run build + unit tests:**
   - Download `GoogleService-Info.plist` into `Config/GoogleService-Info.plist` (git-ignored; required keys shown in [`Config/GoogleService-Info.example.plist`](Config/GoogleService-Info.example.plist)).
   - Generate the Xcode project, inspect available simulators, and run the `35/35` unit test suite:
     ```bash
     xcodegen generate
     xcrun simctl list devices available
     xcodebuild -project WattwalkHybrid.xcodeproj -scheme Wattwalk \
       -destination 'generic/platform=iOS Simulator' \
       -derivedDataPath build/DerivedData -quiet build
     xcodebuild -project WattwalkHybrid.xcodeproj -scheme Wattwalk \
       -destination 'platform=iOS Simulator,name=<your-ios-27-simulator>' \
       -only-testing:WattwalkTests test
     ```
   - On first Debug launch with Firebase configured, register the printed App Check debug token under Firebase Console -> App Check -> Apps -> Manage debug tokens.
5. **Configure and run the Chrome `/judge` web companion:**
   - Copy [`web/.env.example`](web/.env.example) to `web/.env.local` (git-ignored) and fill in your Firebase Web App credentials and reCAPTCHA Enterprise site key, or skip it to launch in local offline demo mode.
   - Enable Chrome Built-in AI flags at `chrome://flags`: `"Gemma 4 for Built-in AI"` and `#prompt-api-for-gemini-nano-multimodal-input`.
   - Start locally or build:
     ```bash
     cd web && npm install && npm run dev
     npm run build
     ```
   - Both iOS and Web automatically fall back from `gemini-4-neon` to free-tier `gemini-4-hydrogen` if billing is not active on `<your-project-id>`.

## Pre-existing work vs. built Nov 11-30, 2026

- **Pre-existing work (prior to Nov 11, 2026):** Prior Wattwalk commercial audit product specifications covering the LA EBEWE Phase II A/RCx checklist structure, HVAC nameplate field vocabulary, glare-banner quick-fix UX, and continuous voice-walk concept. No pre-existing application source code was imported into this repository.
- **Built during #BuildHybridAI 2026 (Nov 11-30, 2026; implemented Nov 27-30, 2026):** The entire codebase in this repository, including the standalone iOS 27 SwiftUI app (`App/`), LA EBEWE Phase I + Phase II ASHRAE Standard 211 engine (`T -> 999` ID normalizer, LAMC Table 91.9708.2 due dates, 10 exemption pathways, 17 checks across 15 `LA-*`/`PM-*` rules), `HybridAI` router, `ONLY_ON_DEVICE` `PrivacyRedactor` + append-only `PrivacyReceipt` log, `HybridFieldTools` shared `FoundationModels.Tool` copilot, Gemini Live API Ladder Mode + 4-tool router, 3-tier Rooftop Solar Screening + App-Check-protected Gen 2 Cloud Function, RoomPlan LiDAR Shoelace spatial math + Gemini conditioning classifier, Walkthrough Video Cross-Check, 6-page utility PDF parser, Server Prompt Template DQC remediation, Google Maps/Search Grounding UI compliance, Python Code Execution math audit, 3-page Compliance Dossier PDF + ESPM v27.0 XML + DOE BuildingSync v2.5 XML exporter, Chrome `/judge` companion (`web/`), security rules, Remote Config template, and all 35 unit tests across 7 suites.

## Synthetic demo fixture disclaimer

All built-in demo records in [`App/DemoFixtures.swift`](App/DemoFixtures.swift) and `web/src/data/` (`Wilshire Plaza Tower`, temporary ID `T00021` -> `999000000021`, sample LADWP/SoCalGas meter numbers, sample glared RTU nameplate, sample tenant lease PII snippet, 6-page utility invoice PDF, and generated 10-second walkthrough MP4) are **100% synthetic test fixtures**. They contain zero real tenant, customer, utility account, or building owner data.

## License

GNU Affero General Public License v3.0 (`AGPL-3.0`), Copyright 2026 Omer Bese. See [`LICENSE`](LICENSE).
