# Wattwalk Master Build Specification (LA EBEWE Phase I Hybrid AI)

This document is the single source of truth for building Wattwalk for **#BuildHybridAI 2026** (deadline **Monday, Nov 30, 2026, 2:00 PM PT**). Every file path, Swift 6 type, Firebase SDK `13.1.1` API signature, Firestore JSON field, validation formula, JSON schema, and verification command is specified verbatim so any coding agent can implement it cleanly in sequential tasks with zero guesswork.

Domain and hackathon reference docs:
- `docs/research/LA_EBEWE_PHASE_I_AUTOMATION.md`
- `docs/research/EBEWE_HYBRID_AI_BLUEPRINT.md`

---

## 0. Non-Negotiable Rules & Compiler Guardrails

1. **Zero em dashes or en dashes:** Never emit Unicode em dash (`\u2014`) or en dash (`\u2013`) characters in code, comments, strings, docs, UI labels, or commit messages. Use `:`, `,`, parentheses, or ASCII `-`.
2. **Zero secrets in Git:** Never commit `Config/GoogleService-Info.plist`, `web/.env.local`, App Check debug token UUIDs, API keys, service accounts, or developer machine paths.
3. **Keep `LICENSE` (`AGPL-3.0`) untouched.**
4. **Swift 6 Strict Concurrency & SDK `13.1.1` Exact Rules:**
   - Platform: **Xcode 27.2**, **iOS 27.0**, **Swift 6.0**, **`firebase-ios-sdk` `13.1.1`** via SPM (`project.yml` + `xcodegen generate`).
   - Always `import FirebaseAILogic` (NEVER `import FirebaseAI`).
   - Do **NOT** reference removed v12 APIs (`HybridModel`, `GenerativeModelSession`, `FirebaseAI.SystemLanguageModel`).
   - Do **NOT** call deprecated `GenerationConfig(temperature:...)`. Use ONLY `GenerationConfig(maxOutputTokens: nil, responseMIMEType: "application/json", responseSchema: schema)`.
   - Always initialize Firebase AI Logic with replay protection:
     `FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true)`
   - Verified SDK `13.1.1` signatures:
     - `ai.geminiLanguageModel(name: String)` -> conforms to Apple's `LanguageModel` protocol (`LanguageModelSession(model: ..., instructions: ...)`).
     - `ai.generativeModel(modelName: String, generationConfig: GenerationConfig?, systemInstruction: ModelContent?)`
     - `ai.templateGenerativeModel().generateContent(templateID: String, inputs: [String: Any])`
     - `InlineDataPart(data: Data, mimeType: String)` (for `"image/jpeg"`, `"application/pdf"`, `"video/mp4"` <= 14 MB)
     - `FileDataPart(uri: String, mimeType: String)` (for `"gs://\(ref.bucket)/\(ref.fullPath)"`)
     - `Storage.storage().reference(withPath: path).putDataAsync(data, metadata: metadata)` and `.putFileAsync(from: url, metadata: metadata)`
     - `AppCheck.setAppCheckProviderFactory(...)` MUST execute BEFORE `FirebaseApp.configure()`.
     - `FirestoreSettings().cacheSettings = PersistentCacheSettings(sizeBytes: 100 * 1024 * 1024 as NSNumber)`
     - `try? await Firestore.firestore().disableNetwork()` / `enableNetwork()`
5. **Cloud Model Policy:**
   - Default flagship cloud model everywhere: **`gemini-4-neon`** (read from `RemoteConfigService.shared.cloudModelName`, default `"gemini-4-neon"`).
   - No Google Search Grounding, no Google Maps Grounding, no Flash TTS audio.
6. **Build & Check After Every Task:**
   - Regenerate Xcode project whenever files are added/removed or `project.yml` changes: `xcodegen generate`
   - iOS build: `xcodebuild -project WattwalkHybrid.xcodeproj -scheme Wattwalk -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData -quiet build`
   - iOS unit tests (after Task 1): `xcodebuild -project WattwalkHybrid.xcodeproj -scheme Wattwalk -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath build/DerivedData test` (or first available iOS 27 simulator from `xcrun simctl list devices available`).
   - Em-dash lint before every commit:
     `python3 -c 'import pathlib; bad=[str(p) for p in pathlib.Path(".").rglob("*") if p.is_file() and not any(x in p.parts for x in (".git","build","node_modules","dist","WattwalkHybrid.xcodeproj")) and p.suffix in {".swift",".md",".ts",".tsx",".json",".yml",".rules",".html",".css"} and ("\u2014" in p.read_text("utf-8","ignore") or "\u2013" in p.read_text("utf-8","ignore"))]; assert not bad, f"Dashes in {bad}"; print("OK: 0 em/en dashes")'`

---

## 1. Target File Tree

### Files to Keep / Update
- `.gitignore` (add `*.docx`, `web/node_modules/`, `web/dist/`, `web/.env*`, `!web/.env.example`, `.firebase/`)
- `project.yml` (add `FirebaseFirestore`, `FirebaseAuth`, `FirebaseStorage`, `WattwalkTests` target, set App Attest environment to `production`, `MARKETING_VERSION: "1.0.0"`)
- `Config/Wattwalk.entitlements` (generated/updated by XcodeGen to `production`)
- `App/WattwalkApp.swift` (App Check + Firestore 100 MB offline cache + Anonymous Auth + `BenchmarkStore` + `BuildingsHomeView`)
- `App/RemoteConfigService.swift` (`cloud_model_name = "gemini-4-neon"`, `dqc_server_template_id = "ebewe-espm-dqc-audit-v1"`, `local_confidence_threshold = 82`, prompt variants)
- `App/LocalOCR.swift` (keep existing `VNRecognizeTextRequest` `.accurate` helper)
- `App/HybridAI.swift` (4-policy hybrid router + `ContinuousClock` telemetry + `@Generable` structs)
- `App/Prompts.swift` (all iOS prompts committed in-repo)
- `App/SourceBadge.swift` (engine telemetry pill + `InferenceTelemetryBar` persistent header)
- `README.md` (updated in Task 10 with Judge Fast Path, Firebase AI Logic Call Index, AGPL-3.0, Pre-Existing Work Disclosure)

### New iOS Files to Create
- `App/EBEWEModels.swift` (all Phase I domain models + `CrossCheckAudit` + `PrivacyReceipt` + `InferenceTelemetry`)
- `App/EBEWERulesEngine.swift` (Building ID `T -> 999` normalizer, eligibility & 9 exemptions, LA aggregation wizard, 17-rule validator)
- `App/PrivacyRedactor.swift` (`ONLY_ON_DEVICE` regex-first PII scrubber + Apple FM compliance flag extractor + `PrivacyReceipt` factory)
- `App/CloudComplianceService.swift` (`gemini-4-neon` Walkthrough Video + Snapshot Cross-Check via Firebase Storage `FileDataPart`, Multi-Page LADWP/SoCalGas PDF OCR, Server Prompt Template DQC Audit)
- `App/BenchmarkStore.swift` (dual persistence: local `Documents/ebewe_buildings.json` + Cloud Firestore `buildings` & `privacyReceipts`, `NWPathMonitor`, `Simulated Basement Offline` toggle wired to `Firestore.disableNetwork()`, automatic Wi-Fi cross-check & PDF upgrade queue)
- `App/ESPMExporter.swift` (ESPM Property CSV, Single-Meter Copy-Paste TSV, collapsed ESPM v27.0 XML preview, LADBS 3-Gate PDF Checklist via `UIGraphicsPDFRenderer`)
- `App/DemoFixtures.swift` (1-Tap Judge Demo Building `Wilshire Plaza Tower`, synthetic meter/lobby/lease JPEGs, synthetic 6-page LADWP+SoCalGas PDF, and programmatic 10-second `AVAssetWriter` walkthrough MP4)
- `App/BuildingsHomeView.swift` (Portfolio list, 1-Tap Judge Demo button, New Building sheet, About sheet)
- `App/BuildingWorkspaceView.swift` (4-Step segmented compliance workspace: `1. Intake`, `2. Walk & Cross-Check`, `3. Bills & DQC`, `4. Export & File`)
- `App/Step1IntakeView.swift` (Building ID normalizer, CBC vs ESPM GFA, collapsible 9-Pathway Exemptions & `ladbs.ebewe@lacity.org` packet)
- `App/Step2WalkthroughView.swift` (Basement Meter Scanner, Lobby Hours & Property Use Details, Walkthrough Video Recorder/Picker, `ONLY_ON_DEVICE` Tenant PII Gate + Privacy Receipt Drawer, Wi-Fi `gemini-4-neon` Cross-Check Results & "Go Back & Verify" cards)
- `App/Step3BillsAndDQCView.swift` (PDF importer + Sample 6-page LADWP/SoCalGas PDF button, Queued PDF list, LA Aggregation Wizard, 17-Rule DQC Scorecard + Server Template Remediation)
- `App/Step4ExportView.swift` (ESPM CSV/TSV 1-tap clipboard copy, collapsible v27.0 XML preview, LADBS 3-Gate Checklist & Shareable PDF)
- `Tests/EBEWERulesEngineTests.swift` (unit tests for ID normalization, vacancy non-exemption, shared read dates vs gaps/overlaps, mandatory water, 8-digit SoCalGas naming, and regex PII redaction)

### Legacy iOS Files to Remove (in Task 6 once new views compile)
- `App/Models.swift`
- `App/WalkStore.swift`
- `App/WalksHomeView.swift`
- `App/WalkDetailView.swift`
- `App/CaptureSheet.swift`
- `App/SampleNameplate.swift`
- Legacy root `SPEC.md` (already deleted in working tree; commit removal in Task 1)

### New Backend Config, Prompts & Chrome Web Companion Files to Create
- `prompts/ebewe-espm-dqc-audit-v1.md` (exact Handlebars Server Prompt Template text + setup instructions)
- `firebase.json` (Hosting `public: "web/dist"` with SPA rewrite `** -> /index.html`, Firestore rules, Storage rules)
- `firestore.rules` (Auth-gated buildings with immutable demo protection + append-only `privacyReceipts` requiring `bytesSentToCloud == 0`)
- `storage.rules` (Auth-gated UID-scoped `walkthroughs/` and `bills/` capped at `50 MB`)
- `web/package.json`, `web/tsconfig.json`, `web/vite.config.ts`, `web/index.html`, `web/.env.example`
- `web/src/main.tsx`, `web/src/index.css`, `web/src/types/ebewe.ts`
- `web/src/services/firebase.ts` (Firebase Web App + App Check `ReCaptchaV3Provider` + Anonymous Auth + Firestore + Remote Config + offline demo fallback when env vars missing)
- `web/src/services/hybridAI.ts` (`firebase/ai` `InferenceMode.PREFER_ON_DEVICE` Chrome Gemini Nano 4 with `inCloudParams: { model: "gemini-4-neon" }` reading `response.inferenceSource`)
- `web/src/services/espmExport.ts` (desktop 1-click TSV copy-paste & CSV download helpers)
- `web/src/App.tsx` (Thin Desktop Filing Desk & `/judge` Console)
- `docs/SECURITY.md`, `docs/TEST-MATRIX.md`, `docs/DEVPOST.md`

---

## 2. Exact Cross-Platform Firestore & JSON Contract

Both iOS (`App/EBEWEModels.swift`) and Web (`web/src/types/ebewe.ts`) MUST use these **exact camelCase JSON keys** and **ISO-8601 date strings** (`JSONEncoder.dateEncodingStrategy = .iso8601` / TypeScript ISO strings) so documents written by iOS render identically on `/judge`:

### 2.1 `buildings/{buildingId}` Document Schema
```json
{
  "id": "UUID-string",
  "ownerUid": "firebase-anon-uid-or-local",
  "workspaceCode": "la-ebewe-demo",
  "isImmutableDemo": false,
  "updatedByPlatform": "ios",
  "createdAt": "2026-11-28T20:00:00Z",
  "updatedAt": "2026-11-28T20:05:00Z",
  "reportingYear": 2025,
  "buildingName": "Wilshire Plaza Tower",
  "rawBuildingID": "T00021",
  "normalizedBuildingID": "999000000021",
  "address": "3500 Wilshire Blvd",
  "postalCode": "90010",
  "ownership": "privately_owned",
  "primaryType": "office",
  "cbcGrossSqFt": 84500,
  "espmGrossSqFt": 72000,
  "yearBuilt": 1978,
  "occupancyPercent": 91,
  "hasPhysicalGasMeter": true,
  "residentialAccountCount": 0,
  "enrolledLADWPWholeBuildingWaterSync": false,
  "solarMode": "none",
  "mistakenlyLoggedGrossSolarWithNetGrid": false,
  "exemption": {
    "selectedPathway": "none",
    "claimsLowOccupancyOnly": false,
    "supportingNotes": ""
  },
  "meterScans": [
    {
      "id": "UUID",
      "createdAt": "ISO8601",
      "provider": "LADWP_ELECTRIC",
      "meterSerialNumber": "PM00209-00042119",
      "locationNote": "Basement Vault B2",
      "photoFilename": "local-file.jpg",
      "ocrText": "...",
      "confidencePercent": 92,
      "status": "done",
      "telemetry": {
        "taskName": "Meter Plate Scan",
        "routingMode": "PREFER_ON_DEVICE",
        "engine": "apple_fm",
        "modelName": "SystemLanguageModel",
        "latencyMs": 540,
        "costLabel": "$0",
        "fallbackReason": null,
        "upgradedFromLocal": false
      }
    }
  ],
  "useDetails": {
    "weeklyOperatingHours": 70,
    "numberOfComputers": 145,
    "workersOnMainShift": 160,
    "percentCooled": 100,
    "percentHeated": 100,
    "lowRiseUnits": 0,
    "midRiseUnits": 0,
    "highRiseUnits": 0,
    "bedrooms": 0,
    "laundryHookupsCommon": 0,
    "irrigatedAreaSqFt": 0,
    "commercialRefrigerationUnits": 0,
    "walkInCoolerCount": 0,
    "hasCookingFacilities": false,
    "coldStoragePercent": 0,
    "hotelRoomCount": 0,
    "openParkingSqFt": 0,
    "partiallyEnclosedParkingSqFt": 0,
    "completelyEnclosedParkingSqFt": 12500,
    "hasSupplementalParkingHeat": false,
    "vacantGrossSqFt": 4200,
    "walkthroughNote": "...",
    "confirmedByUser": true
  },
  "recordedVideoFilename": "walkthrough-demo.mp4",
  "crossCheckAudit": {
    "ranAt": "ISO8601",
    "snapshotsReviewedCount": 3,
    "videoReviewed": true,
    "tenantDocsKeptOnDeviceCount": 1,
    "overallSummary": "...",
    "findings": [
      {
        "id": "UUID",
        "category": "go_back_and_verify",
        "title": "Missed 3rd Water Meter in Garage Vault",
        "detail": "Video 00:08 shows compound water meter 90126258 not logged on device.",
        "videoTimestamp": "00:08",
        "recommendedFieldKey": "add_water_meter",
        "recommendedValue": "90126258",
        "applied": false
      }
    ],
    "telemetry": {}
  },
  "billEntries": [
    {
      "id": "UUID",
      "serviceAccountNumber": "5736850334",
      "meterNumber": "PM00209-00042119",
      "provider": "LADWP_ELECTRIC",
      "startDate": "2025-01-06",
      "endDate": "2025-02-06",
      "daysInPeriod": 31,
      "usage": 24800,
      "unit": "kWh",
      "multiplier": 40,
      "costUSD": 4960.0,
      "isEstimated": false,
      "isExcludedSewerOrFire": false,
      "sourcePDFName": "LADWP_Commercial_2025.pdf"
    }
  ],
  "dqcAIRemediation": {
    "generatedAt": "ISO8601",
    "usedServerTemplate": true,
    "templateID": "ebewe-espm-dqc-audit-v1",
    "text": "...",
    "telemetry": {}
  },
  "checklist": {
    "sharedCorporatePortalEmail": "compliance@wilshireplaza.example",
    "ladbsRegistrationFeePaid": false,
    "ladbsRegistrationReceiptNumber": "",
    "ladbsPropertyAdminID": "",
    "espmStandardBuildingIDConfigured": true,
    "espmWholeBuildingMetersAssociated": true,
    "espmDataQualityCheckerPassed": false,
    "ladbsDataRequestTransmitted": false,
    "espmSubmissionDateString": "",
    "ladbsComplianceVerifiedPostIngestion": false
  },
  "blockerCount": 2,
  "warningCount": 1
}
```

### 2.2 `privacyReceipts/{receiptId}` Document Schema (Append-Only)
```json
{
  "id": "UUID-string",
  "buildingId": "UUID-string",
  "workspaceCode": "la-ebewe-demo",
  "createdAt": "ISO8601",
  "documentLabel": "Suite 400 Tenant Lease Utility Clause",
  "redactedSummary": "Lease Section 14.3 grants owner annual utility consumption disclosure rights for LA EBEWE benchmarking.",
  "hasUtilityDisclosureLeaseClause": true,
  "cisrEPABenchmarkingChecked": false,
  "scrubbedNamesCount": 1,
  "scrubbedPhonesCount": 1,
  "scrubbedEmailsCount": 1,
  "scrubbedAccountDigitsCount": 1,
  "bytesSentToCloud": 0,
  "platform": "ios",
  "telemetry": {
    "taskName": "Tenant PII Redaction",
    "routingMode": "ONLY_ON_DEVICE",
    "engine": "apple_fm",
    "modelName": "SystemLanguageModel",
    "latencyMs": 390,
    "costLabel": "$0",
    "upgradedFromLocal": false
  }
}
```

---

## 3. Detailed Task-by-Task Implementation Blueprint

Execute tasks **in strict order (Task 1 -> Task 10)**. Run the verification command at the end of EVERY task before committing straight to `main`.

---

### Task 1: Project Configuration, `.gitignore`, Firebase Stack & Entitlements
1. Edit `.gitignore` to ignore `*.docx`, `web/node_modules/`, `web/dist/`, `web/.env`, `web/.env.*`, `.firebase/`, and explicitly allow `!web/.env.example`.
2. Edit `project.yml`:
   - Under `targets.Wattwalk.entitlements.properties`, change `com.apple.developer.devicecheck.appattest-environment` from `development` to **`production`** (Debug builds use `AppCheckDebugProviderFactory`; TestFlight/Release requires `production` App Attest).
   - Set `MARKETING_VERSION: "1.0.0"`, `CURRENT_PROJECT_VERSION: "1"`.
   - Update `INFOPLIST_KEY_NSCameraUsageDescription` and `INFOPLIST_KEY_NSPhotoLibraryUsageDescription` to mention meter nameplates, lobby signage, and walkthrough videos for LA EBEWE benchmarking.
   - Add `FirebaseFirestore`, `FirebaseAuth`, `FirebaseStorage` under `targets.Wattwalk.dependencies` (using the existing `Firebase` package `13.1.1`).
   - Add `WattwalkTests` (`type: bundle.unit-test`, `platform: iOS`, `sources: [path: Tests]`, `dependencies: [target: Wattwalk]`, `GENERATE_INFOPLIST_FILE: YES`, `TEST_HOST: "$(BUILT_PRODUCTS_DIR)/Wattwalk.app/$(BUNDLE_EXECUTABLE_PATH)"`, `BUNDLE_LOADER: "$(TEST_HOST)"`).
3. Update `App/RemoteConfigService.swift`:
   - Keys: `cloud_model_name` (default **`"gemini-4-neon"`**), `dqc_server_template_id` (default `"ebewe-espm-dqc-audit-v1"`), `local_confidence_threshold` (default `82`), `note_prompt_variant`, `photo_prompt_variant`, `pdf_prompt_variant`, `summary_prompt_variant` (default `"default"`).
4. Update `App/WattwalkApp.swift` (temporarily keeping `WalkStore`/`WalksHomeView` until Task 6 swaps in `BenchmarkStore`/`BuildingsHomeView` so the build stays green at every task):
   - Add `ProductionAppCheckProviderFactory` returning `AppAttestProvider(app: app) ?? DeviceCheckProvider(app: app)` in `#else`; keep `AppCheckDebugProviderFactory()` in `#if DEBUG`, strictly before `FirebaseApp.configure()`.
   - Configure `FirestoreSettings()` with `PersistentCacheSettings(sizeBytes: 100 * 1024 * 1024 as NSNumber)`.
   - Sign in anonymously via `Auth.auth().signInAnonymously()` inside a non-blocking `Task` when `FirebaseApp.app() != nil`.
5. Create `Tests/SmokeTests.swift` asserting `RemoteConfigService.defaultCloudModelName == "gemini-4-neon"`.
6. **Verify:** Run `xcodegen generate && xcodebuild -project WattwalkHybrid.xcodeproj -scheme Wattwalk -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData -quiet build`, run em-dash lint, commit (including `git rm SPEC.md` + `docs/`).

---

### Task 2: LA EBEWE Phase I Domain Models, 17-Rule Engine & Unit Tests
1. Create `App/EBEWEModels.swift`:
   - Define `EBEWERoutingMode` (`onlyOnDevice`, `preferOnDevice`, `preferInCloud`, `onlyInCloud`), `ExecutionEngine` (`appleFoundationModels`, `localVisionAndRules`, `cloudGemini`, `serverPromptTemplate`, `queuedOffline`), and `InferenceTelemetry` with computed `pillTitle`:
     - `.appleFoundationModels` + `.onlyOnDevice` -> `"Privacy Lock · Apple FM · $0 · \(latencyMs)ms"`
     - `.appleFoundationModels` -> `"On-Device · Apple FM · $0 · \(latencyMs)ms"`
     - `.localVisionAndRules` + `.onlyOnDevice` -> `"Privacy Lock · Local Rules · 0B Cloud · \(latencyMs)ms"`
     - `.localVisionAndRules` -> `"On-Device · Vision + Rules · $0 · \(latencyMs)ms"`
     - `.cloudGemini` -> `"\(upgradedFromLocal ? "Cloud Upgraded" : "Cloud") · \(modelName) · \(latencyMs)ms"`
     - `.serverPromptTemplate` -> `"Cloud Template · \(modelName) · \(latencyMs)ms"`
     - `.queuedOffline` -> `"Queued Offline · Auto-Upgrades Online"`
   - Define all domain structs matching Section 2.1 & 2.2 verbatim (`EBEWEBuilding`, `OwnershipClassification`, `PrimaryPropertyType`, `ExemptionPathway`, `ExemptionScreening`, `MeterUtilityProvider`, `MeterCaptureStatus`, `PhysicalMeterScan`, `PropertyUseDetails`, `ReconciliationCategory` [`.verified`, `.upgraded`, `.goBackAndVerify`], `ReconciliationFinding`, `CrossCheckAudit`, `PrivacyReceipt`, `SolarMeteringMode`, `UtilityBillEntry`, `QueuedPDFImport`, `ValidationSeverity`, `ValidationIssue`, `DQCAIRemediation`, `LADBSChecklistState`).
2. Create `App/EBEWERulesEngine.swift` (pure `enum`, zero network calls, strictly `ONLY_ON_DEVICE`):
   - `normalizeBuildingID(_ raw: String)`: strips whitespace/hyphens; if matches `^[Tt](\d{1,9})$`, converts to `"999" + zeroPadded9` (`wasTemporaryID = true`, `isValid12Digit = true`); else checks `count == 12 && allSatisfy(\.isNumber)`.
   - `isValidFiveDigitZIP(_ zip: String)` and `isStrictEightDigitSoCalGasMeter(_ meterName: String)`.
   - `evaluateEligibility(for building: EBEWEBuilding)`:
     - Coverage: `cbcGrossSqFt >= ownership.minimumCBCSqFt` (`20_000` private/state; `7_500` City).
     - AB 802: `isCovered && cbcGrossSqFt >= 50_000` -> notifies that LA EBEWE automatically satisfies California AB 802 (per Feb 2026 CEC rule).
     - Standalone parking note if `primaryType == .standaloneParking && isCovered`.
     - Explicit misconception warning if `exemption.claimsLowOccupancyOnly == true`: `"Not Exempt: Per LADBS Feb 2026 FAQs, < 50% occupancy or 100% vacancy alone does NOT exempt a building under LAMC 91.9705.3."`
     - Formatted `ladbs.ebewe@lacity.org` email subject/body for all 9 real exemption/extension pathways (`Exempt - [ID] - [Address]`, `HCAI Exemption Request - LADBS Building ID: ...`, May 2 deadline for sound stage).
   - `evaluateAggregationGuidance(for building: EBEWEBuilding)`:
     - Deduplicates meter serials across `meterScans` + non-excluded `billEntries`.
     - LADWP: `>= 3` meters -> Self-Certification Whole-Building Aggregation (`Electric Aggregate - Whole Building` in `kWh` + `Water Aggregate - Whole Building` Mixed Indoor/Outdoor in `ccf`, March 1 cutoff, 4-6 wk lead time, mandatory direct reply to `usagedata@ladwp.com`, never duplicate applications). `< 3` meters -> Proof of Ownership + Owner Consent + Tenant Consent (or lease disclosure clause).
     - SoCalGas: `!hasPhysicalGasMeter` -> All-electric (zero gas meters). Commercial (`residentialAccountCount == 0`): `>= 3` -> AB 802 portal (`eebenchmarking.socalgas.com/ab802/`); `1-2` -> CISR (`EPA Benchmarking` checkbox) + strict `^\d{8}$` meter naming. Residential/Mixed-Use (`residentialAccountCount >= 1`): `>= 5` vs `1-4`.
     - Solar PV: guidance per `SolarMeteringMode` + warning against `R + N` double counting.
   - `validateBuilding(_ building: EBEWEBuilding) -> [ValidationIssue]`:
     - Implements all 17 rules (`LA-ID-01`, `LA-ID-02`, `LA-FEE-01`, `LA-WTR-01`, `LA-GAS-08`, `PM-SOL-01`, `PM-COV-01`, `PM-GAP-01`, `PM-DUR-01`, `PM-ASC-01`, `PM-GFA-01`, `PM-PRK-01`, `PM-USE-01`, `PM-VAC-01`, `PM-OUT-01`).
     - CRITICAL date math: Parse `YYYY-MM-DD` in UTC Gregorian calendar. Sort each meter's non-excluded bills by `startDate`. Pairwise `diff = daysBetween(prev.endDate, next.startDate)`: `0` (shared LADWP read date like `2/6-3/6`, `3/6-4/6`) and `1` (next day) are VALID; `diff > 1` = Blocker gap; `diff < 0` = Blocker overlap. Energy bill span `> 65` days = Warning (`PM-DUR-01`).
3. Create `Tests/EBEWERulesEngineTests.swift` testing:
   - `T00021 -> 999000000021`, standard 12-digit ID, invalid ID,
   - Low-occupancy non-exemption warning,
   - Shared LADWP read dates (`0`-day diff passes) vs 12-day gap (`PM-GAP-01` blocker) vs overlap (`PM-GAP-01` blocker),
   - Mandatory water blocker (`LA-WTR-01`),
   - Strict 8-digit SoCalGas naming (`LA-GAS-08`),
   - Parking `> ESPM GFA` score blocker (`PM-PRK-01`) and `> 10%` vacancy warning (`PM-VAC-01`).
4. **Verify:** `xcodegen generate`, Simulator build + `xcodebuild test` green, em-dash lint, commit.

---

### Task 3: Hybrid AI Router, Regex-First `PrivacyRedactor` & `gemini-4-neon` Cloud Services
1. Create `prompts/ebewe-espm-dqc-audit-v1.md`:
   - Exact Handlebars Server Prompt Template (`{{buildingSummaryJson}}`, `{{calendarYear}}`) targeting `gemini-4-neon` + 3-step Firebase Console setup instructions.
2. Update `App/Prompts.swift`:
   - Prompt builders for:
     - `meterExtractionInstructions(variant:)` (short, terse for Apple FM 4,096-token budget; enforces 8-digit SoCalGas and `PM`/`M` LADWP electric IDs),
     - `useDetailsExtractionInstructions(variant:)` (lobby hours + ESPM Property Use Details),
     - `redactedLeaseComplianceInstructions()` (runs ONLY on already-regex-scrubbed text),
     - `walkthroughCrossCheckInstructions()` (compares on-device JSON vs walkthrough MP4 + non-PII snapshots, flagging missed meters/PCs/refrigerators with `MM:SS` timestamps and "Go Back & Verify" warnings),
     - `utilityBillPDFExtractionInstructions(variant:)` (parses per `SA #`, applies `MULTIPLIER`, sums `SMALL + LARGE` water dials into `HCF`, tags `LASAN` Sewer/Fire/Trash as `Excluded_Sewer_Fire`),
     - `dqcRemediationFallbackInstructions()` (exact mirror of `prompts/ebewe-espm-dqc-audit-v1.md` if server template is missing).
3. Create `App/PrivacyRedactor.swift` (`@MainActor enum`, **STRICT `ONLY_ON_DEVICE`, ZERO CLOUD IMPORTS OR FALLBACK**):
   - **Step A (Deterministic Regex First: Guarantees `0` Leaked Digits & Prevents Apple FM Guardrail Refusals):**
     - Scrub emails (`[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}` -> `[REDACTED_EMAIL]`),
     - Scrub US phones (`(\+?1[\s.-]?)?\(?\d{3}\)?[\s.-]?\d{3}[\s.-]?\d{4}` -> `[REDACTED_PHONE]`),
     - Scrub utility account / SSN / card digit sequences (`\b\d{3}[\s-]?\d{2,3}[\s-]?\d{4}\b` and `(?i)(acct|account|ssn|card)\s*#?:?\s*[\d\s-]{6,}` -> `[REDACTED_ACCOUNT]`),
     - Scrub labeled tenant/signer names (`(?i)(tenant|lessee|customer of record|contact|signed by)\s*:\s*[^\n,;]+` -> `$1: [REDACTED_NAME]`).
     - Count exact replacements in `scrubbedNamesCount`, `scrubbedPhonesCount`, `scrubbedEmailsCount`, `scrubbedAccountDigitsCount`.
   - **Step B (On-Device `SystemLanguageModel.default` `@Generable`):**
     - Pass ONLY the scrubbed text (`< 4,000` chars) to `LanguageModelSession(model: SystemLanguageModel.default, ...)` generating `RedactedComplianceFlags(hasUtilityDisclosureLeaseClause: Bool, cisrEPABenchmarkingChecked: Bool, redactedSummary: String)`.
     - If `SystemLanguageModel.default` is unavailable (e.g., Simulator) or throws, fall back to deterministic keyword checks on the scrubbed text and tag engine as `.localVisionAndRules` (`Privacy Lock · Local Rules · 0B Cloud`).
     - Return `PrivacyReceipt` with `bytesSentToCloud = 0`.
   - Add a unit test in `Tests/EBEWERulesEngineTests.swift` confirming raw name/phone/email/account digits never appear in `receipt.redactedSummary` and `receipt.bytesSentToCloud == 0`.
4. Update `App/HybridAI.swift`:
   - `private static var firebaseAI: FirebaseAI { FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true) }`
   - Keep `cloudModelName` reading `RemoteConfigService.shared.cloudModelName` (`"gemini-4-neon"`).
   - Add `@Generable` structs (`GeneratedMeterScan`, `GeneratedUseDetails`) with terse `@Guide` descriptions.
   - `scanMeterPlate(imageData:locationNote:isOnline:)`:
     1. Run `LocalOCR.recognizeText(in: imageData)`.
     2. Run `SystemLanguageModel.default` (`LanguageModelSession`) when available and `ocr.count < 6_000`.
     3. If local confidence `>= RemoteConfigService.shared.localConfidenceThreshold` (default `82`) AND `!needsCloudVerification` -> return `.done` with `.appleFoundationModels` telemetry.
     4. If offline or local unavailable -> extract deterministic regex fallback (`PM\d+-\d+`, `M\d+-\d+`, `\b\d{8}\b`), return `.queuedForCloud` so Wi-Fi Cross-Check upgrades it!
     5. If online and low confidence (or local unavailable) -> escalate to `ai.geminiLanguageModel(name: cloudModelName)` inside `LanguageModelSession` using the exact same `GeneratedMeterScan` struct!
   - `extractWalkthroughUseDetails(note:lobbyPhotoData:propertyType:isOnline:)`:
     - Runs `LocalOCR` if `lobbyPhotoData != nil` -> `SystemLanguageModel.default` (`LanguageModelSession` generating `GeneratedUseDetails`) -> escalates to `ai.geminiLanguageModel(name: cloudModelName)` if online and local unavailable.
5. Create `App/CloudComplianceService.swift` (`@MainActor enum`, **`gemini-4-neon` + `FirebaseStorage` + `TemplateGenerativeModel`**):
   - **`runWalkthroughCrossCheck(building:videoURL:snapshotJPEGs:)`:**
     - Uploads `videoURL` (when present) to `Storage.storage().reference(withPath: "walkthroughs/\(uid)/\(UUID().uuidString).mp4")` via `putFileAsync` -> `FileDataPart(uri: "gs://\(ref.bucket)/\(ref.fullPath)", mimeType: "video/mp4")` (or falls back to `InlineDataPart(data: videoData, mimeType: "video/mp4")` if `< 14 MB` and Storage upload fails).
     - Attaches up to 5 non-PII meter/lobby JPEG snapshots via `InlineDataPart(data: jpeg, mimeType: "image/jpeg")`.
     - Passes serialized compact on-device inventory JSON + strict JSON `Schema` (`overallSummary`, `findings: [{category: "verified"|"upgraded"|"go_back_and_verify", title, detail, videoTimestamp, recommendedFieldKey, recommendedValue}]`) to `ai.generativeModel(modelName: cloudModelName, generationConfig: GenerationConfig(responseMIMEType: "application/json", responseSchema: crossCheckSchema))`.
     - Returns `CrossCheckAudit` with `tenantDocsKeptOnDeviceCount = building.privacyReceipts.count` and real `ContinuousClock` latency telemetry (`Cloud · gemini-4-neon · <ms>ms`).
   - **`parseUtilityBillPDF(pdfData:filename:)`:**
     - Uses `InlineDataPart(data: pdfData, mimeType: "application/pdf")` if `< 14 MB`, else uploads to `Storage` `bills/\(uid)/...pdf` and uses `FileDataPart`.
     - Calls `gemini-4-neon` with strict JSON `Schema` returning `utilityProvider`, `accountNumber`, and `meters[]` (`serviceAccountNumber`, `meterNumber`, `fuelType` in `["Electric_Grid","Natural_Gas","Potable_Water","Excluded_Sewer_Fire"]`, `billingStartDate`, `billingEndDate`, `daysInPeriod`, `usageValue`, `unit` in `["kWh","HCF_ccf","therms"]`, `multiplier`, `costUSD`, `isEstimated`).
     - Maps decoded rows into `[UtilityBillEntry]` (setting `isExcludedSewerOrFire = (fuelType == "Excluded_Sewer_Fire")`).
   - **`runDQCRemediationAudit(building:issues:)`:**
     - Calls `ai.templateGenerativeModel().generateContent(templateID: RemoteConfigService.shared.dqcServerTemplateID, inputs: ["buildingSummaryJson": json, "calendarYear": building.reportingYear])`.
     - On success: returns `DQCAIRemediation(usedServerTemplate: true, ..., telemetry: .serverPromptTemplate)`.
     - If server template fails (e.g., not provisioned in a cloner's Firebase Console): falls back transparently to `ai.generativeModel(modelName: cloudModelName)` with `Prompts.dqcRemediationFallbackInstructions()` and honestly records `usedServerTemplate: false` and `fallbackReason: "server template not provisioned; used in-repo prompt"`.
6. **Verify:** `xcodegen generate`, Simulator build + unit tests green, em-dash lint, commit.

---

### Task 4: Synthetic LA Demo Fixtures & ESPM Export Package (`DemoFixtures.swift`, `ESPMExporter.swift`)
1. Create `App/DemoFixtures.swift`:
   - `makeJudgeDemoBuilding() -> EBEWEBuilding`: `Wilshire Plaza Tower`, `rawBuildingID: "T00021"`, `address: "3500 Wilshire Blvd"`, `postalCode: "90010"`, `cbcGrossSqFt: 84_500`, `espmGrossSqFt: 72_000`, `completelyEnclosedParkingSqFt: 12_500`, `vacantGrossSqFt: 4_200`, pre-populated with realistic initial intake ready for Step 2-4 testing.
   - Programmatic JPEG renderers (`UIGraphicsImageRenderer`):
     - `makeLADWPElectricPlateJPEG()` (`CARRIER / LADWP ELECTRIC METER PM00209-00042119 · CT MULTIPLIER 40 · 480V 3-PH`)
     - `makeSoCalGasPlateJPEG()` (`SOCALGAS NATURAL GAS METER · SERIAL 48291037 · THERMS`)
     - `makeLobbyHoursSignJPEG()` (`WILSHIRE PLAZA BUILDING HOURS · MON-FRI 7:00 AM - 8:00 PM · SAT 8:00 AM - 1:00 PM`)
     - `makeTenantLeaseSnippetText()` (fake tenant `"Jane Doe"`, phone `"(213) 555-0199"`, email `"jdoe@tenant-example.com"`, `"Account #573-685-9912"`, plus Section 14.3 utility disclosure clause & CISR EPA Benchmarking checkbox text).
   - `makeSampleLADWPAndSoCalGasPDF() -> Data`:
     - Uses `UIGraphicsPDFRenderer` to generate a clean **6-page multi-service commercial invoice PDF**:
       - Page 1: Master Account Summary (`ACCOUNT NUMBER: 573 685 0000`, `3500 Wilshire Blvd, Los Angeles, CA 90010`).
       - Page 2: `SA #: 5736850334` Electric Meter `PM00209-00042119` (`MULTIPLIER: 40`, Jan-Jun + Jul 27-Dec 31 rows, with an **intentional 12-day gap between `2025-07-15` and `2025-07-27`** so the 17-rule DQC catches it live!).
       - Page 3: `SA #: 5736850411` Electric Meter `M00019-00008761` (Garage/Common Area lighting).
       - Page 4: `SA #: 5736850502` Compound Water Meter `90126258` with **`SMALL` dial `373 HCF` + `LARGE` dial `177 HCF` = `550 HCF` Total** across 12 months.
       - Page 5: `SA #: 5736850998` **`LASAN Bureau of Sanitation Sewer Charges`** and `SA #: 5736850999` **`Standby Fire Service`** (must be tagged `Excluded_Sewer_Fire`!).
       - Page 6: **SoCalGas Commercial Statement** for 8-digit meter `48291037` (`therms`, 12 full months).
   - `makeSampleWalkthroughVideoURL() async throws -> URL`:
     - Uses `AVAssetWriter` + `AVAssetWriterInputPixelBufferAdaptor` to synthesize a crisp **10-second `720x480` H.264 `.mp4`** showing 4 labeled scene cards (`00:00` Lobby Hours Plaque `70 hrs/wk`, `00:03` Floor 4 Office showing `18` active workstations/PCs, `00:06` Floor 4 Breakroom showing `2` Commercial Refrigerators + `1` Walk-In Cooler, `00:08` Subterranean Garage Vault showing **3rd Water Meter `90126258` SMALL+LARGE Dials**). Because the initial on-device capture logs `0` refrigerators and only `2` meters, running `gemini-4-neon` Walkthrough Cross-Check on this clip reliably triggers real **"Go Back & Verify"** warnings with exact `MM:SS` timestamps!
2. Create `App/ESPMExporter.swift`:
   - `generatePropertySetupCSV(for building: EBEWEBuilding) -> String` (matches ESPM Add Properties columns + `Los Angeles Building ID`).
   - `generateMeterCopyPasteTSVs(for building: EBEWEBuilding) -> [(meterTitle: String, tsv: String)]` (tab-delimited `Start Date\tEnd Date\tUsage\tCost\tEstimation` rows ready for 1-tap `UIPasteboard.general.string` into ESPM Manage Bills).
   - `generateESPMv27XMLPreview(for building: EBEWEBuilding) -> String` (`<property>`, `<additionalIdentifier>`, `<meter>`, `<meterData>` XML previews).
   - `generateLADBSChecklistPDF(for building: EBEWEBuilding, issues: [ValidationIssue]) -> Data` (`UIGraphicsPDFRenderer` 1-page compliance summary with exact 12-digit Building ID, NTC Box 1 ZIP, 3-Gate instructions, `$64.66` fee vs `$202 -> $707` escalation schedule, and 5-year LAMC 91.9707 record retention fields).
3. **Verify:** `xcodegen generate`, Simulator build + tests green, em-dash lint, commit.

---

### Task 5: Dual Persistence Store (`BenchmarkStore.swift`) & Automatic Wi-Fi Queue
1. Create `App/BenchmarkStore.swift` (`@MainActor @Observable final class`):
   - Holds `buildings: [EBEWEBuilding]`, `lastTelemetry: InferenceTelemetry?`, `systemOnline: Bool`, `simulateBasementOffline: Bool`, `hasPendingFirestoreWrites: Bool`, `activeWorkspaceCode: String` (default `"la-ebewe-demo"`).
   - Toggling `simulateBasementOffline`:
     - When `true`: calls `try? await Firestore.firestore().disableNetwork()` (if Firebase configured).
     - When `false`: calls `try? await Firestore.firestore().enableNetwork()`, then triggers `await processWiFiQueue()`.
   - Local persistence: writes `Documents/ebewe_buildings.json` + `Documents/media/` (`*.jpg`, `*.pdf`, `*.mp4`) atomically so the app works 100% offline or without `GoogleService-Info.plist`.
   - Firestore real-time sync (when `FirebaseApp.app() != nil`):
     - Mirrors every building mutation to `Firestore.firestore().collection("buildings").document(building.id.uuidString)` (excluding local-only file paths if needed, keeping `updatedByPlatform = "ios"`, `blockerCount`, `warningCount`, `normalizedBuildingID`).
     - Writes each new `PrivacyReceipt` once (append-only) to `Firestore.firestore().collection("privacyReceipts").document(receipt.id.uuidString)`.
     - Attaches `addSnapshotListener(includeMetadataChanges: true)` on the workspace query to update `hasPendingFirestoreWrites` (`snapshot.metadata.hasPendingWrites`) in real time!
   - `processWiFiQueue()`: automatically processes `.queuedForCloud` PDF imports via `CloudComplianceService.parseUtilityBillPDF` and upgrades `.queuedForCloud` low-confidence meter scans via `HybridAI` / `gemini-4-neon` as soon as `isOnline` flips true!
   - Action methods: `loadJudgeDemoBuilding()`, `createBuilding(...)`, `captureMeterScan(...)`, `extractUseDetails(...)`, `redactTenantDocument(...)`, `runWalkthroughCrossCheck(...)`, `applyCrossCheckFinding(...)`, `importPDFBill(...)`, `runDQCRemediation(...)`.
2. **Verify:** `xcodegen generate`, Simulator build + tests green, em-dash lint, commit.

---

### Task 6: 4-Step iOS 27 SwiftUI UI & Legacy File Cleanup
1. Update `App/SourceBadge.swift`:
   - `InferenceTelemetryBar`: compact top bar showing `Online` (green) vs `Basement Offline` (orange), Firestore sync pill (`Synced` vs `Pending Sync`), queued count badge, and the active `InferenceTelemetry.pillTitle` color-coded by engine (Emerald = Apple FM `$0`, Violet = Privacy Lock `0B Cloud`, Cobalt = Cloud `gemini-4-neon`, Amber = Queued Offline).
   - `TelemetryBadge`: per-card badge showing exact executed model, latency `ms`, and honest fallback reason if any.
2. Create `App/BuildingsHomeView.swift`:
   - Lists saved `EBEWEBuilding` records (building name, normalized 12-digit ID, blocker/warning pill, queued pill).
   - Top CTA card when empty + toolbar action: **"Load 1-Tap LA Judge Demo Building"** (`Wilshire Plaza Tower`) and **"New Building"**.
   - `AboutView` listing `Apple Foundation Models` availability, `RemoteConfigService.shared.cloudModelName` (`gemini-4-neon`), `App Check` status, Workspace Code, and `AGPL-3.0` license.
3. Create `App/BuildingWorkspaceView.swift` + 4 step subviews:
   - Persistent `InferenceTelemetryBar` + `Simulate Basement Offline` toggle + 4-step Picker (`1. Intake`, `2. Walk`, `3. Bills`, `4. Export`).
   - `App/Step1IntakeView.swift`: Building ID input with live `T -> 999` badge, 5-digit ZIP, Ownership, Property Type, CBC vs ESPM GFA, AB 802 auto-satisfaction badge, and `DisclosureGroup("Exemptions & Time Extensions (No PE Required)")` showing the 9 pathways, low-occupancy warning, and copyable `ladbs.ebewe@lacity.org` email draft.
   - `App/Step2WalkthroughView.swift`:
     - **2A. Basement Meter & Hours Scan:** Camera / Library / Sample LADWP Electric Plate / Sample SoCalGas Plate / Sample Lobby Hours Decal + 1-Tap Confirmed Property Use Details card (`DisclosureGroup` for Multifamily/Retail/Parking/Vacancy fields).
     - **2B. Tenant Lease & CISR Privacy Gate (`ONLY_ON_DEVICE`):** Text/Sample Tenant Lease button -> runs `PrivacyRedactor` -> shows violet `Privacy Lock · 0B Cloud` badge + **"View Privacy Receipts"** drawer listing exact scrubbed counts (`Names`, `Phones`, `Emails`, `Accounts`, `0B Sent to Cloud`).
     - **2C. Wi-Fi Walkthrough Video & Snapshot Cross-Check (`gemini-4-neon`):** Attach/Record Walkthrough Video or tap **"Generate 10s Demo Walkthrough Video"** -> tap **"Run `gemini-4-neon` Cross-Check"** -> displays privacy wall summary (`"X snapshots + 1 video reviewed · Y tenant docs kept strictly on-device"`) and interactive reconciliation cards (**Verified** green, **Upgraded** blue, **Go Back & Verify** amber with `MM:SS` video timestamp + **1-Tap Apply Fix** button!).
   - `App/Step3BillsAndDQCView.swift`:
     - `.fileImporter(allowedContentTypes: [.pdf])` + **"Import Sample 6-Page LADWP & SoCalGas PDF"** button (queues automatically if offline!).
     - Summary of parsed SAs (`Electric kWh` with `40x` CT multiplier badge, `Water HCF = ccf` dual-dial sum badge, `SoCalGas therms`, and `Excluded Sewer/Fire` pill).
     - `DisclosureGroup("LA Multi-Tenant Aggregation & Solar PV Helper")` showing exact LADWP `>= 3` / `< 3` and SoCalGas `>= 3` / `>= 5` steps + Solar PV mode.
     - **17-Rule LA + ESPM DQC Scorecard** + **"Run Server Template Remediation (`gemini-4-neon`)"** button.
   - `App/Step4ExportView.swift`:
     - **ESPM Single-Meter Copy-Paste** rows with 1-tap Copy to Clipboard + `ShareLink` for **ESPM Property CSV**.
     - `DisclosureGroup("ESPM Web Services v27.0 XML Preview")` with copyable XML.
     - **LADBS 3-Gate Submission Checklist** (`~$64.66` registration fee vs `$202 -> $707` 30-day cliff, shared corporate email warning, `ladbsservices2.lacity.org/EBEWE`, `portfoliomanager.energystar.gov`, `dbs.lacity.gov/benchmarking2025`, 5-year receipt fields) + `ShareLink` for **LADBS 3-Gate Compliance PDF**.
4. Switch `App/WattwalkApp.swift` root from `WalkStore`/`WalksHomeView` to `BenchmarkStore`/`BuildingsHomeView`, and delete legacy files (`Models.swift`, `WalkStore.swift`, `WalksHomeView.swift`, `WalkDetailView.swift`, `CaptureSheet.swift`, `SampleNameplate.swift`).
5. **Verify:** `xcodegen generate`, Simulator build + ALL unit tests green, em-dash lint, commit.
6. **OMER GATE (Saturday Night):** Run on physical iOS 27 iPhone (Phase 0 smoke check: Airplane Mode Apple FM + online `gemini-4-neon` Cross-Check + Firestore sync), then archive and upload **TestFlight `v1.0.0 (Build 1)`**!

---

### Task 7: Firebase Security Rules & Hosting Config (`firebase.json`, `firestore.rules`, `storage.rules`)
1. Create `firestore.rules`:
   - `buildings/{buildingId}`: `allow read: if request.auth != null; allow create: if request.auth != null; allow update, delete: if request.auth != null && resource.data.isImmutableDemo != true;`
   - `privacyReceipts/{receiptId}`: `allow read: if request.auth != null; allow create: if request.auth != null && request.resource.data.bytesSentToCloud == 0; allow update, delete: if false;`
2. Create `storage.rules`:
   - `match /walkthroughs/{uid}/{fileName}` and `match /bills/{uid}/{fileName}`: `allow read, write: if request.auth != null && request.auth.uid == uid && request.resource.size < 50 * 1024 * 1024;`
3. Create `firebase.json` pointing Hosting `public` to `web/dist` with SPA rewrite `** -> /index.html`, plus `firestore.rules` and `storage.rules`.
4. **Verify:** Em-dash lint, commit. (Do NOT run `firebase deploy` until Omer approves!)

---

### Task 8: Thin Chrome Desktop Filing Desk (`web/` -> `/judge`)
1. Scaffold `web/` with Vite + React 19 + TypeScript + Tailwind CSS (`firebase` v12.5+/v13.x JS SDK including `firebase/ai`, `firebase/app-check`, `firebase/auth`, `firebase/firestore`, `firebase/remote-config`).
2. Create `web/.env.example` (NO real keys in git; read real values from git-ignored `web/.env.local`):
   - `VITE_FIREBASE_API_KEY`, `VITE_FIREBASE_AUTH_DOMAIN`, `VITE_FIREBASE_PROJECT_ID`, `VITE_FIREBASE_STORAGE_BUCKET`, `VITE_FIREBASE_MESSAGING_SENDER_ID`, `VITE_FIREBASE_APP_ID`, `VITE_RECAPTCHA_SITE_KEY`.
3. Create `web/src/types/ebewe.ts` mirroring Section 2.1 & 2.2 verbatim.
4. Create `web/src/services/firebase.ts`:
   - When env vars are present: initialize Firebase app, App Check (`ReCaptchaV3Provider` when `VITE_RECAPTCHA_SITE_KEY` is set; debug token only on localhost via `self.FIREBASE_APPCHECK_DEBUG_TOKEN`), Anonymous Auth, Firestore (`persistentLocalCache`), and Remote Config (`cloud_model_name`, default `"gemini-4-neon"`).
   - When env vars are missing (local cloner preview): smoothly run in local read-only demo mode with a clear banner.
5. Create `web/src/services/hybridAI.ts`:
   - Uses `getAI(app, { backend: new GoogleAIBackend() })` and `getGenerativeModel(ai, { mode: InferenceMode.PREFER_ON_DEVICE, inCloudParams: { model: remoteCloudModel } })` (`"gemini-4-neon"`).
   - Runs **Executive Compliance Brief** generation, reads real `result.response.inferenceSource` (`"ON_DEVICE"` for Chrome Gemini Nano 4 vs `"IN_CLOUD"` for `gemini-4-neon`), and returns `{ text, inferenceSource, modelLabel, latencyMs }`.
   - Gracefully handles non-Chrome / un-downloaded Gemini Nano browsers with honest badge (`IN_CLOUD · gemini-4-neon`).
6. Create `web/src/services/espmExport.ts` & `web/src/App.tsx` (supporting `/` and `/judge` cleanly):
   - Live Firestore `onSnapshot` portfolio sidebar synced from iOS (`iOS Synced` badge + `12-digit Building ID` + blocker count) + **"Load Immutable Judge Demo"** fallback if empty.
   - Main building panel:
     1. **`gemini-4-neon` Walkthrough Cross-Check Findings** (Verified / Upgraded / amber **Go Back & Verify** cards with `MM:SS` timestamps),
     2. **Append-Only Privacy Receipt Audit Log** (`ONLY_ON_DEVICE · 0B Sent to Cloud` with scrubbed PII token counts),
     3. **Chrome Hybrid AI Executive Brief Card** with live `ON_DEVICE · Chrome Gemini Nano 4 · $0` vs `IN_CLOUD · gemini-4-neon` telemetry pill,
     4. **Desktop ESPM Filing Desk:** 1-click Copy-to-Clipboard Single-Meter TSV grids, downloadable Property CSV, and direct links to `ladbsservices2.lacity.org/EBEWE`, `portfoliomanager.energystar.gov`, and `dbs.lacity.gov/benchmarking2025`.
7. **Verify:** `cd web && npm install && npm run build` exits 0 (`tsc` + Vite bundle clean), em-dash lint, commit.

---

### Task 9: Judge-Proof Submission Docs (`README.md`, `SECURITY.md`, `TEST-MATRIX.md`, `DEVPOST.md`)
1. Update `README.md`:
   - Top **For Judges** fast path (live `/judge` URL slot, TestFlight public link slot, YouTube demo link slot, 1-Tap Demo & Airplane Mode instructions).
   - **Where Firebase AI Logic Is Called** table with exact file paths and verified line numbers across both `App/*.swift` and `web/src/services/hybridAI.ts`.
   - **Pre-Existing Work vs Built Nov 11-30, 2026 Disclosure** (explicitly noting Wattwalk planning and Nov 27 `HybridAI` scaffold vs. the full LA EBEWE Phase I hybrid app, `gemini-4-neon` Cross-Check, Privacy Gate, 17-Rule DQC, and Chrome Gemini Nano 4 companion built Nov 27-30).
   - `AGPL-3.0` license section and 4-step setup instructions (`GoogleService-Info.plist` + `web/.env.local`).
2. Create `docs/SECURITY.md` (App Check App Attest + reCAPTCHA v3, `useLimitedUseAppCheckTokens: true`, regex-first `ONLY_ON_DEVICE` PII wall + append-only `firestore.rules`, `storage.rules`, and Firebase Spend Cap circuit breaker section).
3. Create `docs/TEST-MATRIX.md` (physical iOS 27 iPhone Airplane Mode, Xcode Simulator, Chrome Desktop Gemini Nano 4, non-Chrome fallback).
4. Create `docs/DEVPOST.md` (plain-English Devpost submission copy + 2:55 video beat sheet matching the exact implemented features).
5. **Verify:** Full iOS build + `xcodebuild test` + `web` `npm run build` + em-dash lint + secret scan (`git grep -i "AIza"`) all green, commit.

---

## 4. Audit Checklist (For Final High-Tier Review After Implementation)

When the implementation is complete, audit every item below before TestFlight Build 2 and Devpost submission:
1. **Zero Hallucinated / Deprecated SDK Calls:** Verify `import FirebaseAILogic`, `useLimitedUseAppCheckTokens: true`, zero deprecated `GenerationConfig(temperature:)`, `AppCheck.setAppCheckProviderFactory` strictly before `FirebaseApp.configure()`, and `production` App Attest entitlement.
2. **True Privacy Wall Invariant:** Verify `PrivacyRedactor.swift` does NOT import `FirebaseAILogic` or `FirebaseStorage`, runs regex scrubbing BEFORE `SystemLanguageModel.default`, sets `bytesSentToCloud == 0`, and never passes tenant docs to `CloudComplianceService`.
3. **Honest Telemetry Invariant:** Verify every pill reflects true executed engine (`apple_fm` vs `local_vision_rules` vs `cloud_gemini` vs `server_template` vs `ON_DEVICE`/`IN_CLOUD` from `response.inferenceSource`), never hardcoding `"On-Device"` from requested mode.
4. **Regulatory Accuracy Invariant:** Verify `$64.66` registration fee (`$61 + 6%`), `$202` flat fine -> `$707` at 30 days (`+250%`), vacancy non-exemption warning, `T00021 -> 999000000021`, `1 HCF == 1 ccf`, `40x` CT multiplier, shared LADWP read dates accepted (`0` or `1` day diff), and `LA-WTR-01` mandatory water blocker.
5. **Cross-Platform Contract Parity:** Verify Swift `EBEWEBuilding` / `PrivacyReceipt` `Codable` JSON keys match `web/src/types/ebewe.ts` and `firestore.rules` 1-for-1.
6. **Repo Hygiene & Rules:** Zero em/en dashes, zero secrets/API keys/`GoogleService-Info.plist`/`web/.env.local` in git history, `LICENSE` (`AGPL-3.0`) intact, `README.md` line numbers verified accurate, and iOS build + XCTests + `web` build all exit 0.
