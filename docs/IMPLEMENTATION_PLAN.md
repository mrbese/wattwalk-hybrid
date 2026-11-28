# Wattwalk Implementation Plan Index

The complete, file-by-file, low-ambiguity engineering specification is maintained in:
- **`docs/MASTER_BUILD_SPEC.md`** (single source of truth for Tasks 1-9, verified Firebase SDK `13.1.1` Swift APIs, shared iOS + Web Firestore JSON contracts, `firestore.rules`, `storage.rules`, synthetic demo fixtures, and the final Audit Checklist).

Authoritative research references:
- `docs/research/LA_EBEWE_PHASE_I_AUTOMATION.md`
- `docs/research/EBEWE_HYBRID_AI_BLUEPRINT.md`

## Locked Architectural Decisions
- **Cloud Model:** `gemini-4-neon` via Firebase AI Logic (Remote Config `cloud_model_name`, App Check `useLimitedUseAppCheckTokens: true`, Firebase Spend Cap).
- **Dropped:** Google Search Grounding, Google Maps Grounding, and Flash TTS audio.
- **Core Hybrid Differentiator:** Fast offline field capture on iPhone (`Apple Vision` + `Apple Foundation Models`) + strict `ONLY_ON_DEVICE` Tenant PII Gate (`PrivacyReceipt`, `0B` cloud) -> Wi-Fi **Walkthrough Video & Snapshot Cross-Check** via Firebase Storage (`gs://` `FileDataPart`) + `gemini-4-neon` producing Verified / Upgraded / **"Go Back & Verify"** warnings -> Multi-Page LADWP/SoCalGas PDF OCR & 17-Rule ESPM DQC + Server Prompt Template -> **Thin Chrome Gemini Nano 4 Desktop Filing Desk (`/judge`)** synced via Cloud Firestore.
- **License:** Keep `AGPL-3.0` (`LICENSE`).
- **Release Gate:** Phase 0 live hardware smoke test on iOS 27 iPhone + Saturday night TestFlight `v1.0.0 (Build 1)` (`production` App Attest) -> Sunday Build 2 + Chrome `/judge` deploy -> Submit by **Mon Nov 30, 2026 at 12:30 PM PT**.
