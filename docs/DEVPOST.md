# Wattwalk Devpost Submission Draft & Video Beat Sheet

## Tagline
Hybrid AI field compliance for Los Angeles commercial energy audits: private & offline in concrete basements, multimodal Gemini in the cloud on Wi-Fi.

## The Problem
Every year before June 1, 11,498 Los Angeles buildings (>= 20,000 sq ft) must file LA EBEWE Phase I energy and water benchmarking with LADBS or face a $202 fine that jumps 250% to $707 after 30 days plus building permit holds. Yet utility meters, boiler rooms, and parking garages sit in 1970s subterranean concrete vaults where cellular signal dies, and tenant lease/CISR consent documents carry sensitive PII that property owners cannot send to third-party clouds.

## What Wattwalk Does
Wattwalk guides auditors and building managers through a complete 4-step LA EBEWE workflow:
1. **Intake & Exemption Screening:** Normalizes legacy `T` Building IDs (`T00021` -> `999000000021`), checks CBC vs ESPM GFA and AB 802 overlap, guards against the common `<50%` occupancy misconception, and drafts `ladbs.ebewe@lacity.org` exemption packets.
2. **Walkthrough, Privacy Gate & Cloud Cross-Check:** Captures basement meter nameplates and lobby schedules on device (`Apple Vision` + `SystemLanguageModel.default`), scrubs tenant lease PII strictly on device (`ONLY_ON_DEVICE`, `0B` raw PII to cloud), and reconciles a walkthrough video + non-PII snapshots via `gemini-4-neon` (`ONLY_IN_CLOUD`) to flag missed meters or equipment with `MM:SS` timestamps and 1-tap fixes.
3. **Multi-Page Utility PDFs & 17-Rule DQC:** Parses multi-SA LADWP and SoCalGas PDFs (applying `40x` CT multipliers, summing `SMALL + LARGE` compound water dials in `HCF = ccf`, and excluding `LASAN` Sewer/Fire charges), runs 17 deterministic `LA-*`/`PM-*` checks, and generates remediation steps via Firebase AI Logic Server Prompt Templates.
4. **ESPM Export & LADBS 3-Gate Filing:** Generates ESPM Property CSV, 1-tap copy-paste meter TSV grids, v27.0 XML previews, and a shareable LADBS 3-Gate Compliance PDF, synced live with a Chrome `/judge` desktop filing desk powered by `firebase/ai` `InferenceMode.PREFER_ON_DEVICE`.

## How We Built It with Firebase AI Logic
- **iOS Hybrid Router (`App/HybridAI.swift`):** Uses Apple `SystemLanguageModel.default` inside `LanguageModelSession` offline/on-device and swaps in `firebaseAI.geminiLanguageModel(name:)` or `firebaseAI.generativeModel` (`gemini-4-neon`) when online escalation or Wi-Fi queue upgrade is needed across both sub-meters and commercial chiller/RTU nameplates.
- **Unified Hybrid Field Copilot (`App/HybridFieldTools.swift`):** Shares 3 pure `FoundationModels.Tool` implementations (`CheckSiteReadinessTool`, `CheckDQCAndDeadlinesTool`, `CheckEnergyBaselineTool`) identically across `SystemLanguageModel.default` and `firebaseAI.geminiLanguageModel(name:)` with cumulative streaming updates.
- **Live Ladder Mode (`App/LiveLadderSessionService.swift`, `App/LiveLadderToolRouter.swift`):** Uses `ai.liveModel(...)` (`LiveSession` on `gemini-3.1-flash-live-preview` with fallback) for hands-free 16 kHz PCM voice, 1 fps `768 px` camera frames, barge-in speech, and 4 structured function calls (`log_equipment`, `log_water_fixture`, `flag_rcx_issue`, `get_remaining_site_checks`).
- **3-Tier Rooftop Solar Screening (`App/SolarScreeningService.swift`, `functions/index.js`):** Screens commercial roofs via an App Check protected Google Solar Cloud Function (`screenRooftopSolar`), a grounded `Tool.googleMaps()` cloud fallback, and a deterministic `$0` offline model to generate ASHRAE `ECM-PV`.
- **Cloud Multimodal & Server Templates (`App/CloudComplianceService.swift`):** Uses `generativeModel` with strict JSON `Schema` for walkthrough video/snapshot cross-checking (30s H.264 clip + equipment plate JPEGs) and multi-page utility PDF parsing, plus `templateGenerativeModel` (`prompts/ebewe-espm-dqc-audit-v1.md`) and Python code execution verification.
- **Chrome Desktop Companion (`web/src/services/hybridAI.ts`):** Uses `firebase/ai` `InferenceMode` (`PREFER_ON_DEVICE`, `PREFER_IN_CLOUD`, `ONLY_ON_DEVICE`) with streaming executive briefs (`response.inferenceSource === InferenceSource.ON_DEVICE`), Gemini Nano download progress, and hybrid chiller nameplate extraction using both `inCloudParams.generationConfig.responseSchema` and `onDeviceParams.promptOptions.responseConstraint`.
- **Governance & Security:** Firebase App Check (`AppAttestProvider` + `useLimitedUseAppCheckTokens: true`), Firebase Remote Config (`cloud_model_name`, `live_model_name`, `solar_function_url`, `local_confidence_threshold`), Firestore offline cache, and append-only `privacyReceipts` rules.
- **Design & Accessibility:** Dual-canvas architectural design system (Honed Basalt Dark and Sunlit California Limestone Light) with native iOS 27 Liquid Glass navigation chrome, WCAG AA contrast verification, freestanding parametric 3D building maquettes, true-scale Site EUI benchmark ruler, and full Reduce Motion support.

## Pre-Existing Work Disclosure
- **Pre-existing context:** Prior Wattwalk commercial audit product specs (LA EBEWE Phase II A/RCx checklist structure, equipment nameplate field vocabulary, glare-banner quick-fix UX, and continuous voice-walk concept) and an initial `HybridAI` scaffold written on Nov 27, 2026.
- **Built during #BuildHybridAI 2026 (Nov 27-30, 2026):** The complete standalone iOS 27 SwiftUI app (`App/`), 4-step LA EBEWE Phase I + Phase II ASHRAE Standard 211 domain engine, `T -> 999` ID normalizer, LAMC Table 91.9708.2 Phase II due-date lookup, 10 exemption pathways, 17-rule `LA-*`/`PM-*` validator, `ONLY_ON_DEVICE` regex-first `PrivacyRedactor` + append-only `PrivacyReceipt` log, native Apple `RoomPlan` LiDAR Shoelace spatial measurement + `gemini-4-neon` conditioned-area classification, on-device Speech voice dictation + live equipment/water/RCx inventory + Before-You-Leave 12-point A/RCx completeness gate, `gemini-4-neon` Walkthrough Video/Snapshot Cross-Check + Transparent Screen HUD, multi-page LADWP/SoCalGas PDF parser, deterministic ASHRAE 211 90-100% end-use reconciliation + `gemini-4-neon` ECM & Guideline 0.2 RCx financial synthesizer, Server Prompt Template DQC remediation, 3-page Auditor Compliance Dossier PDF + in-app `PDFKit` preview + full ESPM v27.0 XML + DOE BuildingSync v2.5 XML exporter, Firestore offline persistence + `NWPathMonitor` queue, Basalt/Limestone/Copper iOS 27 + Chrome `/judge` UI, and `WattwalkTests` unit suite.

## Links
- **Live `/judge` Chrome Companion:** `https://fb-ailogic26vrt-3291.web.app/judge`
- **Public GitHub Repo:** `https://github.com/mrbese/wattwalk-hybrid`
- **TestFlight Public Link (iOS 27):** `https://testflight.apple.com/join/gKQfgFSs`
- **YouTube Demo Video (<= 3 min):** `<ADD_YOUTUBE_URL>`

## 3-Minute Video Beat Sheet (<= 2:55)
- `0:00 - 0:25`: Audience & pain (LA EBEWE 11,498 buildings, June 1 deadline, $202 -> $707 cliff, concrete basement dead zones).
- `0:25 - 0:55`: Airplane Mode on iPhone: tap **Launch Wilshire Walkthrough**, scan LADWP electric + SoCalGas plates and lobby hours (`On-Device · Apple FM · $0`).
- `0:55 - 1:20`: Still offline: run **2B Tenant Lease & CISR Redaction** (`ONLY_ON_DEVICE`), open Privacy Receipts (`0B Raw PII to Cloud`, `LOCAL CACHE`).
- `1:20 - 2:00`: Turn network back on: queued items sync (`ONLINE · SYNCED`), generate 10s Demo Video, run `gemini-4-neon` Walkthrough Video Cross-Check, tap `00:08` timestamp cue to jump to HUD and apply missed compound water meter fix in 1 tap.
- `2:00 - 2:30`: Open **03 Bills**, tap **Sample 6-Page PDF**, inspect `40x` CT multiplier + `SMALL+LARGE` water + `LASAN` exclusion, run 17-rule DQC + Server Template remediation catching July gap.
- `2:30 - 2:55`: Open Chrome `/judge` desk (`https://fb-ailogic26vrt-3291.web.app/judge`) synced live from iOS, generate Chrome Gemini Nano 4 brief, copy meter TSV & tap **Share LADBS Compliance PDF**.
