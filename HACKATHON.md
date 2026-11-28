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
| Gen AI app that calls Firebase AI Logic at runtime (imported and actually called in code, not just named in the README) | `App/HybridAI.swift`, called from the check screen. Needs a real feature |
| iOS: Apple Foundation Models for local execution via Firebase AI Logic | `App/HybridAI.swift`. Not run on a device yet |
| App Check (debug tokens accepted) | `App/WattwalkApp.swift`: debug provider in Debug, App Attest in Release. Debug token not registered yet |
| Public GitHub repo with all source, assets, setup instructions and the value proposition | Repo exists, **private** until Omer says to publish |
| Open source license visible in the About section | AGPL-3.0 (`LICENSE`), chosen so nobody can build a closed product on this code |
| No production API keys, live cloud secrets, confidential data or PII in the repo, form or test instructions | `GoogleService-Info.plist` and key files are git-ignored |
| Demo video: public on YouTube, 3 minutes or less, English, app running on iOS | Missing |
| Devpost text: how we used Firebase AI Logic, features, value proposition | Missing |
| Pre-existing work disclosed, with a summary of what was built in the period | This repo is new (2026-11-27). Disclose that it builds on Omer's earlier Wattwalk planning and the `HybridAI` service first written on 2026-11-27 in his private repo |
| Runs consistently and works as shown | Not yet shown |
| Free, English, no third-party logos or ads in the submission | Keep in mind for the video |
| Strongly encouraged: a test build for judges (TestFlight public link) | Missing |

## 3. Stage two: how it is scored

Four criteria, equal weight, 1 to 5 each, averaged. Ties break in this order.

1. **Technological implementation:** how well it is built and how well it uses **hybrid inference**. The routing must do real work in the product.
2. **Design:** a complete, coherent product experience, not a technical proof of concept.
3. **Potential impact:** a specific, credible problem for a real audience, shown working.
4. **Quality of the idea:** a creative, non-obvious use of AI Logic, with real understanding of the problem.

Organizer advice from the build session: the first 30 seconds of the video should show the customer and the use case. Keep sensitive data on device and send to the cloud only what you are comfortable sending. Both on-device and cloud paths are expected.

## 4. Our angle (proposal, not decided)

Energy auditors work in basements, mechanical rooms and roofs where signal drops. On-device first with cloud fallback is a real need there: read and log equipment offline in the field, and let the cloud do the hard reads when signal returns.

## 5. Technical notes

- **iOS pattern:** check `SystemLanguageModel.default.availability`. If available, open a `LanguageModelSession` on the local model. Otherwise pass Firebase AI Logic's `geminiLanguageModel(name:)` into the same `LanguageModelSession`, so prompt and structured output code stay identical. Firebase SDK 13 has no `HybridModel` on iOS, so the app makes the routing choice itself (`HybridAI.Mode`).
- **Routing policy is per feature:** prefer on device (cost, privacy, offline) or prefer cloud with on-device fallback (quality when online). Show which model answered.
- **Cloud extras that score well:** server prompt templates (prompts kept in the Firebase console, out of the public repo), Remote Config for model names and prompt variants, Gemini Live API, Google Maps grounding, text-to-speech, image input.
- **Docs:** https://firebase.google.com/docs/ai-logic/hybrid, https://firebase.google.com/docs/ai-assistance/agent-skills, the open source "Friendly Meals" sample.
- **Build session:** https://youtu.be/lEsZMYkftiU.

## 6. Accounts and money

- **Firebase project:** `fb-ailogic26vrt-3291`, from the Sprint 3 quota account (sent Fri Nov 27, valid 4 days). The iOS app `co.wattwalk.app.dev` is registered there. Fees after the 4 days or above quota are Omer's. Prefer the free Gemini Developer API for anything that must keep working through judging (Dec 10 to 16).
- **Browsers:** the hackathon Google account lives in a separate Chrome profile. Agents do not use Omer's normal Chrome profile for Google Cloud or Firebase console work. Console steps are Omer's.
- **Keys** never enter this repo. Local tooling and keys stay outside it.

## 7. Working rules

- This repo will be public. No secrets, no private plans, no paths from Omer's machine, no personal data.
- Keep the valuable parts out of the code: prompts in server prompt templates, model names in Remote Config.
- No em dashes anywhere. Edit files with the Edit and Write tools. Secrets only in 1Password.
- Commit straight to `main` after the build passes. Making the repo public, console changes, spending and submitting on Devpost need Omer's yes.
- The private repo `mrbese/wattwalk` is reference only. Copy a piece in only when the feature needs it, and only if it is fine to publish.

## 8. Open decisions for Omer

1. Which feature carries the hybrid story (section 4 is a proposal).
2. Which iPhone the video is filmed on (needs Apple Intelligence on iOS 27).
3. Copyright holder in the README: Omer Bese or Bonjuur, Inc. (prizes are paid to the organization if it enters).
