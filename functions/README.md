# Wattwalk Cloud Functions (`screenRooftopSolar`)

Gen 2 HTTPS Cloud Function ([`index.js`](index.js)) that proxies Google Maps Geocoding and the Google Maps Solar API (`solar.googleapis.com/v1/buildingInsights:findClosest`) so `GOOGLE_SOLAR_API_KEY` never ships in the iOS binary or public repository.

## Security and 3-tier fallback

- **Replay-protected App Check:** Every `POST` request must include `X-Firebase-AppCheck` from `AppCheck.appCheck().limitedUseToken()` ([`App/SolarScreeningService.swift#L43`](../App/SolarScreeningService.swift#L43)). [`index.js#L31`](index.js#L31) verifies and immediately consumes each single-use token via `getAppCheck().verifyToken(appCheckToken, { consume: true })` (HTTP `401` on missing/replayed tokens).
- **Imagery quality ladder:** Queries `HIGH` satellite imagery first, falling back to `MEDIUM` ([`index.js#L99-L111`](index.js#L99-L111)), and returns usable roof area, panel count, peak sun hours, and annual DC kWh.
- **Automatic client fallback:** If this function is not deployed or unreachable, [`App/SolarScreeningService.swift`](../App/SolarScreeningService.swift) degrades cleanly from Tier A (this function) to Tier B (Firebase AI Logic `Tool.googleMaps()` grounding) to Tier C (`$0` offline LA Climate Zone 9 commercial PV math).

## Deploy to your own Firebase project

```bash
cd functions && npm install && cd ..
firebase functions:secrets:set GOOGLE_SOLAR_API_KEY --project <your-project-id>
firebase deploy --only functions --project <your-project-id>
```

Then update `solar_function_url` in [`remoteconfig.template.json#L19`](../remoteconfig.template.json#L19) to `https://us-central1-<your-project-id>.cloudfunctions.net/screenRooftopSolar` and run `firebase deploy --only remoteconfig --project <your-project-id>`.
