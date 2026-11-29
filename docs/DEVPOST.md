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
- **iOS Hybrid Router (`App/HybridAI.swift`):** Uses Apple `SystemLanguageModel.default` inside `LanguageModelSession` offline/on-device and swaps in `firebaseAI.geminiLanguageModel(name:)` (`gemini-4-neon`) seamlessly when online escalation is needed.
- **Cloud Multimodal & Server Templates (`App/CloudComplianceService.swift`):** Uses `generativeModel` with strict JSON `Schema` for walkthrough video/snapshot cross-checking and multi-page utility PDF parsing, plus `templateGenerativeModel` for Server Prompt Template DQC remediation (`prompts/ebewe-espm-dqc-audit-v1.md`).
- **Chrome Desktop Companion (`web/src/services/hybridAI.ts`):** Uses `firebase/ai` `InferenceMode.PREFER_ON_DEVICE` (Chrome Gemini Nano 4 with `gemini-4-neon` fallback) reading `response.inferenceSource` honestly.
- **Governance & Security:** Firebase App Check (`AppAttestProvider` + `useLimitedUseAppCheckTokens: true`), Firebase Remote Config (`cloud_model_name`, `local_confidence_threshold`), Firestore offline cache, and append-only `privacyReceipts` rules.

## 3-Minute Video Beat Sheet (<= 2:55)
- `0:00 - 0:25`: Audience & pain (LA EBEWE 11,498 buildings, June 1 deadline, $202 -> $707 cliff, concrete basement dead zones).
- `0:25 - 0:55`: Airplane Mode on iPhone: load `Wilshire Plaza Tower`, scan LADWP electric + SoCalGas plates and lobby hours (`On-Device · Apple FM · $0`).
- `0:55 - 1:20`: Still offline: run `ONLY_ON_DEVICE` Tenant Lease PII Gate, open Privacy Receipts (`0B Raw PII to Cloud`, `Pending Sync`).
- `1:20 - 2:00`: Turn network back on: queued items sync, run `gemini-4-neon` Walkthrough Video + Snapshot Cross-Check, apply `00:08` missed compound water meter fix in 1 tap.
- `2:00 - 2:30`: Import 6-page LADWP/SoCalGas PDF, inspect `40x` CT multiplier + `SMALL+LARGE` water + `LASAN` exclusion, run 17-rule DQC + Server Template remediation catching July gap.
- `2:30 - 2:55`: Open Chrome `/judge` desk synced live from iOS, generate Chrome Gemini Nano 4 brief, copy meter TSV & share LADBS 3-Gate PDF.
