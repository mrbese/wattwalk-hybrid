# Wattwalk Chrome `/judge` Filing Desk

Desktop companion for the Wattwalk iOS LA EBEWE field instrument, hosted on Cloudflare Pages (`https://judge.wattwalk.co`) and mirrored on Firebase Hosting (`https://wattwalk-judge.web.app`). It syncs field dossiers and append-only `0B Raw PII` receipts from Firestore, generates hybrid AI executive briefs, runs multimodal chiller nameplate verification, and exports EPA Portfolio Manager CSV/TSV files alongside the 3-gate LADBS filing launchpad.

## Hybrid AI & App Check Setup

- **SDK & Routing:** Built with React 19, Vite 6, Tailwind CSS 4, and Firebase JS SDK `13.4.0` (`firebase/ai` with `GoogleAIBackend`, `InferenceMode.PREFER_ON_DEVICE`, `PREFER_IN_CLOUD`, and `ONLY_ON_DEVICE`).
- **Chrome Built-in AI (On-Device `$0`):** In Chrome, open `chrome://flags`, enable **"Gemma 4 for Built-in AI"** and `#prompt-api-for-gemini-nano-multimodal-input`, and relaunch to run executive briefs and multimodal nameplate checks locally on Chrome Gemini Nano.
- **App Check & Cloud Fallback:** Initializes `ReCaptchaEnterpriseProvider` (`web/src/services/firebase.ts`) with `useLimitedUseAppCheckTokens: true` on `getAI` (`web/src/services/hybridAI.ts`). Cloud calls read `cloud_model_name` from Remote Config (default `gemini-4-neon`) and automatically fall back to free-tier `gemini-4-hydrogen` on quota or billing errors.

## Local Preview & Build Verification

The app boots into a complete zero-credential local demo preview (synthetic Wilshire Plaza Tower dossier and privacy receipts) with no `web/.env.local` required:

```bash
cd web
npm install
npm run dev
```

To connect your own Firebase project (Firestore live sync, Remote Config, App Check, and cloud fallback), copy `web/.env.example` to `web/.env.local` and fill in your Firebase Web App config and reCAPTCHA Enterprise site key.

Verify TypeScript types and production bundle output:

```bash
cd web
npm run build
```

Licensed under GNU AGPL-3.0 (`../LICENSE`). Copyright 2026 Omer Bese.
