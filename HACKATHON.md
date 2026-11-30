# #BuildHybridAI 2026: rules and info

Everything this repo is built against. Read it before any work here.

## 1. The event

- **Contest:** #BuildHybridAI 2026, Google (sponsor) and Devpost (administrator). https://firebasehybridaihackathon.devpost.com/ (rules at `/rules`, resources at `/resources`).
- **Deadline:** Monday **Nov 30, 2026, 2:00 PM PT**. Commits pushed after that are not evaluated.
- **Judging:** Dec 10 to 16. Winners around Dec 21.
- **Prizes:** Grand $10,000 (plus interview, blog post), 1st runner up $7,000, 2nd runner up $4,000, **Best iOS $3,000**. One project can win a grand prize and one "Best of".
- **Our platform:** iOS (Apple Foundation Models on device, Gemini in the cloud, both through Firebase AI Logic). Multi-platform is "preferred" but optional.

## 2. Stage one: pass or fail requirements

| Requirement | Status |
| --- | --- |
| Gen AI app that calls Firebase AI Logic at runtime (imported and actually called in code, not just named in the README) | Implemented across `App/HybridAI.swift`, `App/CloudComplianceService.swift`, and `web/src/services/hybridAI.ts` |
| iOS: Apple Foundation Models for local execution via Firebase AI Logic | Implemented (`SystemLanguageModel.default` + `firebaseAI.geminiLanguageModel(name:)`). Verified on physical iPhone 15 Pro (iOS 27.3) and Simulator |
| App Check (debug tokens accepted) | `App/WattwalkApp.swift`: debug provider in Debug, App Attest in Release (`useLimitedUseAppCheckTokens: true`). App Attest active in Firebase Console (`fb-ailogic26vrt-3291`) |
| Public GitHub repo with all source, assets, setup instructions and the value proposition | Complete; ready to flip public when Omer approves |
| Open source license visible in the About section | AGPL-3.0 (`LICENSE`), surfaced in `AboutView` |
| No production API keys, live cloud secrets, confidential data or PII in the repo, form or test instructions | Verified clean (`GoogleService-Info.plist` and key files are git-ignored) |
| Demo video: public on YouTube, 3 minutes or less, English, app running on iOS | Beat sheet ready in `docs/DEVPOST.md`; record on physical iPhone |
| Devpost text: how we used Firebase AI Logic, features, value proposition | Drafted in `docs/DEVPOST.md` |
| Pre-existing work disclosed, with a summary of what was built in the period | Disclosed in `README.md` and `docs/DEVPOST.md` |
| Runs consistently and works as shown | Verified on physical iPhone 15 Pro (`WattwalkPhysicalE2EUITests` E2E), iOS 27 Simulator (`WattwalkTests` 35/35 green), live Cloud Function (App Check enforced), and live Chrome `/judge` (`https://judge.wattwalk.co`, mirror `https://wattwalk-judge.web.app`) |
| Free, English, no third-party logos or ads in the submission | Verified in UI and `/judge` |
| Strongly encouraged: a test build for judges (TestFlight public link) | Public link `https://testflight.apple.com/join/gKQfgFSs` live (Build `1.0.0 (3)` uploaded for `Hackathon Judges` public group) |

## 3. Stage two: how it is scored

Four criteria, equal weight, 1 to 5 each, averaged. Ties break in this order.

1. **Technological implementation:** how well it is built and how well it uses **hybrid inference**. The routing must do real work in the product.
2. **Design:** a complete, coherent product experience, not a technical proof of concept.
3. **Potential impact:** a specific, credible problem for a real audience, shown working.
4. **Quality of the idea:** a creative, non-obvious use of AI Logic, with real understanding of the problem.

Organizer advice from the build session: the first 30 seconds of the video should show the customer and the use case. Keep sensitive data on device and send to the cloud only what you are comfortable sending. Both on-device and cloud paths are expected.

## 4. What we are building

**Audience and problem.** Commercial energy auditors doing Los Angeles EBEWE audits (a city mandate for large buildings). They walk a building and copy equipment nameplates and notes by hand, in basements, mechanical rooms and on roofs where signal is weak or gone.

**The product.** One complete flow: start a building walk, capture each piece of equipment (photo plus a short note), get structured fields back (type, make, model, size, condition), review an inventory list, and end with a walk summary. No debug screens in the product or the video.

**How it maps to the four criteria**

| Criterion | What we build |
| --- | --- |
| Technological implementation (hybrid doing real work) | Two routing policies, each for a stated reason. Notes and site details: on device first (private, works offline). Photo reading: cloud first when online, for quality. Offline capture gets an on-device first pass and is queued; when signal returns the queue upgrades each item through the cloud. Every result shows a badge: answered on device or in the cloud, and why it fell back. Model names in Remote Config. App Check on every cloud call. |
| Design (complete product) | The full walk flow above, polished, with clear states for offline, queued, upgrading and done. |
| Potential impact (real problem, real audience) | Say the audience and the pain in the first 30 seconds of the video. Show a real-looking walk, not a toy prompt. |
| Quality of the idea (non-obvious) | Routing that follows real field conditions, not only "fall back when offline". Privacy by design: tenant and site details never leave the phone. |

**Firebase products to use:** Firebase AI Logic (required), App Check (required), Remote Config (model names and prompt variants). Only if time allows: anonymous Authentication plus Firestore to save walks.

**The video moment.** The Firebase presenter could not take the phone offline in the live demo. We do: turn on airplane mode, capture an item, show the on-device result. Turn the network back on, and the queued item upgrades through the cloud on screen.

**Check early:** whether Apple's on-device model accepts images on iOS 27. If not, the device handles notes and text offline, and photos wait in the queue for the cloud. The story still holds.

**Stretch, only after the core works:** hands-free voice capture with the Gemini Live API (auditor's hands are full on a ladder).

**Out of scope:** sync to a custom backend server, user accounts beyond anonymous sign-in, anything from the private Wattwalk backend. (Note: after the initial Nov 27 plan, scope expanded cleanly to include the thin Chrome `/judge` companion web desk and ESPM/BuildingSync/PDF exports for multi-platform Grand Prize eligibility.)

## 5. Technical notes

- **iOS pattern:** check `SystemLanguageModel.default.availability`. If available, open a `LanguageModelSession` on the local model. Otherwise pass Firebase AI Logic's `geminiLanguageModel(name:)` into the same `LanguageModelSession`, so prompt and structured output code stay identical. Firebase SDK 13 has no `HybridModel` on iOS, so the app makes the routing choice itself (`HybridAI.Mode`).
- **Routing policy is per feature:** prefer on device (cost, privacy, offline) or prefer cloud with on-device fallback (quality when online). Show which model answered.
- **Cloud extras that score well:** Remote Config for model names and prompt variants, server prompt templates, Gemini Live API, Google Maps grounding, text-to-speech, image input.
- **Prompts live in this repo** (in code or a `prompts/` folder), so anyone can read and run the full app. If a server prompt template is used, commit its exact text here too, with setup steps in the README.
- **Docs:** https://firebase.google.com/docs/ai-logic/hybrid, https://firebase.google.com/docs/ai-assistance/agent-skills, the open source "Friendly Meals" sample.
- **Build session:** https://youtu.be/lEsZMYkftiU.

## 6. Accounts and money

- **Firebase project:** `fb-ailogic26vrt-3291`, from the Sprint 3 quota account (sent Fri Nov 27, valid 4 days). The iOS app `co.wattwalk.app.dev` is registered there. Fees after the 4 days or above quota are Omer's. Prefer the free Gemini Developer API for anything that must keep working through judging (Dec 10 to 16).
- **Browsers:** the hackathon Google account lives in a separate Chrome profile. Agents do not use Omer's normal Chrome profile for Google Cloud or Firebase console work. Console steps are Omer's.
- **Keys** never enter this repo. Local tooling and keys stay outside it.

## 7. Working rules

- This repo will be public. No secrets, no private plans, no paths from Omer's machine, no personal data.
- The repo must be complete on its own: all source, prompts, assets and setup steps needed to run the app. It must not depend on the private Wattwalk repo. The only thing left out is each developer's own `GoogleService-Info.plist`.
- No em dashes anywhere. Edit files with the Edit and Write tools. Secrets only in 1Password.
- Commit straight to `main` after the build passes. Making the repo public, console changes, spending and submitting on Devpost need Omer's yes.
- This repository is standalone and does not depend on any private codebase.

## 8. Open decisions for Omer

1. Which iPhone the video is filmed on (needs Apple Intelligence on iOS 27).
2. Copyright holder in the README: Omer Bese or Bonjuur, Inc. (prizes are paid to the organization if it enters).
