# #BuildHybridAI 2026 Winning Strategy & Hybrid iOS Architecture Blueprint

Structured hackathon strategy and technical blueprint distilled from the EBEWE Hybrid AI iOS Blueprint research paper. Formatted with plain ASCII punctuation (no em dashes) per repository rules.

## 1. Hackathon Context & Strategic Positioning

- **Contest:** Google `#BuildHybridAI 2026` on Devpost (`$30,000` total prizes: `$10,000` Grand Prize, `$7,000` 1st Runner-Up, `$4,000` 2nd Runner-Up, `$3,000` Best iOS App).
- **Hard Cutoff:** **Monday, November 30, 2026, at 2:00 PM PT** (target Devpost submission by **12:30 PM PT**). Judging runs **Dec 10-16, 2026**; winners announced around **Dec 21, 2026**. Keep all Firebase services, App Check tokens, and hosted URLs live through Dec 21.
- **Core Thesis ("The Basement Connectivity Boundary"):** Los Angeles has `11,498` publicly disclosed EBEWE buildings (`550.2M sq. ft.`, average construction year `~1975`). Utility meters, lobby directories, and mechanical equipment sit in subterranean concrete vaults and garages where cellular reception drops out. On-device AI (`Apple Vision` + `Apple Foundation Models`) is an operational field requirement in zero-signal zones and a strict privacy boundary for tenant lease/account PII, while Cloud Gemini (`gemini-4-hydrogen` via Firebase AI Logic) handles multi-page LADWP/SoCalGas PDFs, walkthrough video asset counts, 365-day ESPM Data Quality Checks, and Google Maps/Search grounding once back online.
- **Multi-Platform Multiplier:** While targeting **Best iOS App (`$3,000`)** with a native SwiftUI iOS 27 client, pairing a thin zero-login **Chrome Companion Web Dashboard** (`/judge` on Firebase Hosting using Chrome Gemini Nano 4 `InferenceMode.PREFER_ON_DEVICE` over the same Firestore collection) unlocks explicit multi-platform preference for the **`$10,000` Grand Prize** and gives every judge instant hands-on testing without waiting on Apple hardware or TestFlight.

---

## 2. Round 1 Mandatory Compliance Guardrails

Failing any Round 1 check risks elimination (including by automated repo screening) before Round 2 human scoring:

| Requirement | Rule & Implementation Standard | Trap to Avoid |
| --- | --- | --- |
| **Runtime Firebase AI Logic** | Public repo must `import FirebaseAILogic` and execute real inference through it at runtime. | Never call raw Gemini REST endpoints, OpenAI, or Anthropic directly. Index exact call sites and line numbers at the top of `README.md`. |
| **iOS On-Device Model** | Integrate Apple `FoundationModels` (`SystemLanguageModel.default`) paired with Firebase AI Logic (`ai.geminiLanguageModel(name:)` in `LanguageModelSession` on SDK 13.x / iOS 27). | Do not claim Gemini Nano runs on iOS; use `SystemLanguageModel.default` on iPhone and Gemini Nano only on Chrome Desktop Web. |
| **App Check Enforcement** | Mandatory (auto-enforced across Firebase AI Logic since Nov 2, 2026). Register provider strictly before `FirebaseApp.configure()` and pass `useLimitedUseAppCheckTokens: true`. | Never commit a debug token UUID or `GoogleService-Info.plist` to Git. Use `AppAttestProvider` in Release/TestFlight (`.entitlements` set to `production` for archive) and `AppCheckDebugProviderFactory` in Debug. |
| **Free-Tier Cloud Models** | Project must run free of charge through Dec 21 without quota exhaustion. | Stick to free-tier late-2026 models: `gemini-4-hydrogen`, `gemini-3.8-flash`, `gemini-3.5-flash-lite`, and `gemini-3.8-flash-tts`. Avoid retiring Gemini 2.5 models (retiring Dec 1, 2026) and billing-gated models. |
| **Open-Source License** | Public GitHub repo with open-source `LICENSE` visible in GitHub's About sidebar (`Apache-2.0` preferred; `AGPL-3.0` also accepted). | Confirm license file is detected cleanly by GitHub. |
| **Pre-Existing Work Disclosure** | Disclose any prior Wattwalk planning/code and clearly itemize everything built during Nov 11-30, 2026 in both `README.md` and the Devpost form. | Omitting pre-existing context risks compliance flags. |
| **3-Minute YouTube Video** | Public YouTube video in English (with English captions), strictly `<= 2:55` (judges stop at `3:00`). | Never set to Unlisted if rules specify Public; prove Airplane Mode on-device execution inside the first 45 seconds. |

---

## 3. Technical Stack & SDK 13.x (Xcode 27 / iOS 27) Architecture

Our workspace runs **Xcode 27.2 (`27B52`)** targeting **iOS 27.0** with **Firebase iOS SDK `13.1.1`** via Swift Package Manager (`project.yml` + XcodeGen). All key APIs below are verified present in the local `13.1.1` package checkout:

1. **App Check + Replay Protection (`App/WattwalkApp.swift`):**
   - `AppCheckDebugProviderFactory()` in `#if DEBUG`; `AppAttestProvider` (with `DeviceCheckProvider` fallback) in `#else`.
   - `FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true)` for 5-minute single-use replay protection tokens.
2. **Unified `LanguageModelSession` Hybrid Router (`App/HybridAI.swift`):**
   - Both `SystemLanguageModel.default` and `ai.geminiLanguageModel(name:)` conform to Apple's `LanguageModel` protocol and generate identical `@Generable` Swift structs (`@Guide` field constraints).
   - **Four Explicit Routing Modes:**
     - `ONLY_ON_DEVICE`: Tenant lease/utility PII redaction + deterministic local EBEWE validators. Zero cloud fallback ever; writes an append-only `PrivacyReceipt` recording scrubbed PII counts (`0 bytes sent to cloud`).
     - `PREFER_ON_DEVICE`: Meter nameplate OCR structuring, lobby hours plaque OCR, zone Property Use Details, and building summaries. Runs `LocalOCR` (`VNRecognizeTextRequest`) -> `SystemLanguageModel.default` first (`< 4,096` token budget); escalates to `ai.geminiLanguageModel(name:)` only when online and local model is unavailable or `confidencePercent < localConfidenceThreshold` (Remote Config default `82`). On Simulator/ineligible hardware while offline, falls back to deterministic Swift regex/rules clearly badged `On-Device · Vision + Rules Fallback · $0`.
     - `PREFER_IN_CLOUD`: Equipment/nameplate image reading where online multimodal accuracy wins, falling back offline to `LocalOCR` + local model and queuing for automatic cloud upgrade on reconnect.
     - `ONLY_IN_CLOUD`: Multi-page utility bill PDFs (`InlineDataPart` `<= 14 MB` or `FirebaseStorage` `FileDataPart` `gs://`), walkthrough video synthesis, Server Prompt Templates (`ai.templateGenerativeModel()`), and Google Maps / Google Search grounding (`GenerativeModel.Tool.googleMaps()`, `.googleSearch()`). Queues locally when offline.
3. **Cloud Compliance & Governance Services:**
   - **Multi-Page PDF Bill Parser (`GenerativeModel` + JSON `Schema`):** Extracts per-SA LADWP Electric (`kWh` with `MULTIPLIER`), LADWP Water (`SMALL + LARGE` dials summed in `HCF`), SoCalGas (`therms`), and tags Sewer/Fire/Trash as `Excluded_Sewer_Fire`.
   - **Server Prompt Template (`ai.templateGenerativeModel()`):** Executes protected 365-day ESPM DQC commentary (`dqc_server_template_id` from Remote Config), with automatic fallback to in-repo prompt instructions if the server template is not yet provisioned in a cloner's Firebase project.
   - **Grounding with Google Maps & Search (`GroundingMetadata`):**
     - `.googleMaps()` + `ToolConfig(retrievalConfig: RetrievalConfig(location: coordinate, languageCode: "en-US"))` verifies LA City limits vs. West Hollywood / Beverly Hills and parking structure layout, rendering **unmodified `"Google Maps"` source links** immediately below the summary.
     - `.googleSearch()` checks live LADBS EBEWE deadlines, fees, and `dbs.lacity.gov/benchmarkingYYYY` links, rendering `searchEntryPoint.renderedContent` in `WKWebView` plus clickable `groundingChunks` web chips.
   - **Optional Hands-Free Audio Briefing:** `gemini-3.8-flash-tts` when online, falling back seamlessly to `AVSpeechSynthesizer` offline.
   - **Firestore Offline Persistence + Local JSON Resilience:** Enable `PersistentCacheSettings` (`100 MB`) alongside existing local `Documents/walks.json` storage so the app works out-of-the-box without Firebase credentials while syncing live (`hasPendingWrites` badge: `Pending Sync` -> `Synced`) to Firestore and the Chrome Companion when Firebase is active.

---

## 4. Workload Split Matrix (Dual-Zone Basement Architecture)

| LA EBEWE Phase I Task | Routing Mode & Engine | Input -> Output Contract | Why Hybrid Wins Here |
| --- | --- | --- | --- |
| **Step 1: Building ID, Threshold & Exemption Check** | `ONLY_ON_DEVICE` (Deterministic Swift + Apple FM explanation) | 12-digit / `T` Temp ID, ZIP, CBC GFA, 9 exemption flags -> Eligibility verdict + `ladbs.ebewe@lacity.org` packet | Exact municipal code math (`T00021 -> 999000000021`, `>= 20k` GFA, vacancy non-exemption) works instantaneously anywhere. |
| **Step 1: LA Boundary & Live Portal Check** | `ONLY_IN_CLOUD` (`gemini-4-hydrogen` + `.googleMaps()` + `.googleSearch()`) | Address + GPS -> LA vs. enclave verification + live LADBS URL/fee sources | Eliminates border-city and annual URL cutoff hallucinations with compliant Google attribution UI. |
| **Step 2: Basement Meter Nameplate & Lobby Hours** | `PREFER_ON_DEVICE` (`LocalOCR` -> `SystemLanguageModel` `@Generable`, cloud verify if low confidence) | Camera/photo -> `MeterScanResult` (`LADWP` / `8-digit SoCalGas`, serial #, service type, confidence) or `WeeklyOperatingHours` | Zero-signal basement vaults need sub-second `$0` local OCR + structured parsing; low-confidence reads queue for cloud verification. |
| **Step 2: Property Use Details Checklist** | `PREFER_ON_DEVICE` (`SystemLanguageModel` `@Generable`) | Zone notes -> Computers, shift workers, living units, refrigeration cases, parking sq. ft., `>10%` vacancy alert | Captures multi-floor walkthroughs privately inside Apple's 4,096-token window. |
| **Step 2: Tenant Lease / Consent PII Redaction** | `ONLY_ON_DEVICE` (Strict local LLM + regex scrubber, **never cloud**) | Lease clause or tenant bill header -> Masked compliance record + append-only `PrivacyReceipt` | Proves privacy-by-design: tenant names, phones, emails, and full account numbers never leave the iPhone. |
| **Step 2/3: Walkthrough Video & Multi-Page Bill PDF** | `ONLY_IN_CLOUD` (`gemini-4-hydrogen` `GenerativeModel` + JSON `Schema` / `FileDataPart`, offline queue) | 5-12 page LADWP/SoCalGas PDF or MP4 clip -> Multi-SA meter readings (`MULTIPLIER`, `SMALL+LARGE` HCF) & timestamped asset counts | Exceeds on-device context and modality limits; `gemini-4-hydrogen` processes 1M tokens on the free tier. |
| **Step 3: 365-Day ESPM DQC & LA Rules Audit** | Deterministic Swift (`17` `LA-*`/`PM-*` rules) + `templateGenerativeModel()` | Full building + meter bills JSON -> Blocker/warning table + plain-English remediation steps | Combines zero-hallucination date/math checks with server-managed AI remediation guidance. |
| **Step 4: ESPM Export + Audio Briefing** | Deterministic CSV/TSV/XML generator + Hybrid Summary (`PREFER_ON_DEVICE`) + TTS | Validated building -> ESPM copy-paste sheets, v27.0 XML preview, LADBS 3-gate PDF checklist, spoken briefing | Delivers a complete compliance package rather than a tech demo. |

---

## 5. Scoring 5/5 Across All Four Judging Criteria

1. **Technological Implementation (25%, Tie-Breaker #1):**
   - Four distinct routing modes (`ONLY_ON_DEVICE`, `PREFER_ON_DEVICE`, `PREFER_IN_CLOUD`, `ONLY_IN_CLOUD`) driven by real modality, token, connectivity, and privacy constraints.
   - Honest runtime `InferenceTelemetry` pill (`On-Device · Apple FM · $0 · 610ms` vs. `Cloud · gemini-4-hydrogen · 1,840ms` vs. `Queued Offline`).
   - Full Firebase AI Logic breadth: `LanguageModelSession` (`@Generable`), `GenerativeModel` (PDF + image + video + JSON `Schema`), `TemplateGenerativeModel`, `.googleMaps()` & `.googleSearch()` grounding, App Check Limited-Use Tokens, Remote Config model/threshold failover, Firestore offline cache, and Chrome Gemini Nano 4 companion.
2. **Design (25%, Tie-Breaker #2):**
   - Guided 4-step LA EBEWE compliance pipeline (Intake -> Walkthrough & Basement Scan -> Utility Bills & 365-Day DQC -> ESPM Export & LADBS Handoff), zero debug clutter.
   - Persistent top telemetry & connectivity bar, **1-Tap Judge Demo Mode** with realistic synthetic LA fixtures, **Simulated Basement Offline Toggle**, Privacy Receipt drawer, and compliant Maps/Search attribution cards.
3. **Potential Impact (25%, Tie-Breaker #3):**
   - Anchored in `11,498` covered LA buildings, exact `$64.66` filing fee vs. `$202 -> $707` fine + permit hold stakes, and `$375-$495/yr` consultant replacement, producing real ESPM copy-paste/CSV/XML outputs and LADBS checklists.
4. **Quality of the Idea (25%, Tie-Breaker #4):**
   - Authentic physical dead-zone necessity (1975 concrete utility vaults) + strict tenant PII wall + mastery of real LA compliance traps (LADWP multi-SA CT multipliers, compound water dials, 8-digit SoCalGas naming, `T -> 999` Temp IDs, border-enclave Maps verification).

---

## 6. 3-Minute YouTube Demo Beat Sheet (`<= 2:55`)

- **`0:00 - 0:15` Concrete-Basement Hook:** `11,498` LA buildings (`>= 20,000 sq. ft.`) face a June 1 EBEWE deadline where a `$202` fine jumps `250%` to `$707` with permit holds, yet meters sit in 1975 subterranean concrete vaults where cloud-only AI dies.
- **`0:15 - 0:45` Physical iPhone Airplane Mode Proof:** Swipe iOS Control Center -> **Airplane Mode ON** (Wi-Fi + Cellular OFF). Scan LADWP electric (`PM00209-00042119`) and SoCalGas (`48291037`) nameplates + lobby hours decal (`70 hrs/wk`). Zoom on emerald pill: `On-Device · Apple FM · $0 · 640ms`.
- **`0:45 - 1:10` Strict `ONLY_ON_DEVICE` Tenant Privacy Gate:** Still in Airplane Mode, scan a tenant lease utility clause containing PII. Show PII scrubbed locally (`0 bytes sent to cloud`), `PrivacyReceipt` logged, and Firestore chip showing `Pending Sync`.
- **`1:10 - 1:55` Reconnect, Queue Upgrade & Multi-Page LADWP PDF:** Toggle **Airplane Mode OFF**. Queued items sync/upgrade automatically; import the multi-page LADWP + SoCalGas invoice PDF. Cobalt pill (`Cloud · gemini-4-hydrogen`) extracts multiple SA blocks, applies `40x` CT multiplier, sums `373 + 177 = 550 HCF` compound water dials, and excludes `LASAN` Sewer/Fire charges.
- **`1:55 - 2:25` 17-Rule DQC + Server Template + Google Maps Grounding:** Run the 365-day DQC engine + Server Prompt Template (catching a mid-year billing gap and normalizing `T00021 -> 999000000021`), then run **Verify LA Jurisdiction & Parking** with compliant clickable `Google Maps` attribution links.
- **`2:25 - 2:45` Chrome Gemini Nano 4 Companion (`/judge`):** Show the synced building live on Chrome Desktop running `ON_DEVICE` Gemini Nano 4 executive compliance brief + Remote Config & Spend Cap governance.
- **`2:45 - 2:55` Export & Close:** Display the generated ESPM copy-paste/CSV/XML package and LADBS 3-gate checklist, GitHub repo, and `/judge` URL.
