# Firebase AI Logic Usage and Verification Evidence

This catalog maps every Firebase AI Logic capability, on-device counterpart, grounding UI compliance check, security guardrail, and automated unit test in Wattwalk directly to exact file and line references.

## 1. Hybrid inference on iOS 27 (WWDC 2026 `LanguageModelSession` adapter)

On iOS 27 with Firebase iOS SDK `13.1.1`, Wattwalk uses the WWDC 2026 native Apple Foundation Models integration (`SystemLanguageModel.default` + `firebaseAI.geminiLanguageModel(name:)` inside `LanguageModelSession`, per `apple-foundation-models-framework/get-started` and the Nov 12 Build Session) rather than the older experimental `HybridModel` wrapper.

- **Replay-protected client:** [`App/HybridAI.swift#L17`](../App/HybridAI.swift#L17) initializes `FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true)`.
- **On-device `$0` first pass (`PREFER_ON_DEVICE`):**
  - Availability guard: [`App/HybridAI.swift#L134`](../App/HybridAI.swift#L134) (`SystemLanguageModel.default.availability`).
  - Basement meter plates: [`App/HybridAI.swift#L189-L192`](../App/HybridAI.swift#L189-L192) (`LanguageModelSession(model: SystemLanguageModel.default, instructions:)`).
  - Lobby operating hours & Property Use Details: [`App/HybridAI.swift#L446-L449`](../App/HybridAI.swift#L446-L449).
  - Commercial chiller and RTU nameplates: [`App/HybridAI.swift#L565-L568`](../App/HybridAI.swift#L565-L568).
- **Cloud `LanguageModelSession` fallback:** [`App/HybridAI.swift#L479-L481`](../App/HybridAI.swift#L479-L481) swaps in `firebaseAI.geminiLanguageModel(name: candidateModel)` inside the same `LanguageModelSession` and `@Generable` schema.
- **Shared `FoundationModels.Tool` streaming copilot:** [`App/HybridFieldTools.swift#L95-L181`](../App/HybridFieldTools.swift#L95-L181) defines 3 pure tools (`CheckSiteReadinessTool`, `CheckDQCAndDeadlinesTool`, `CheckEnergyBaselineTool`) backed by strictly non-PII `FieldAuditToolContext` ([`#L26`](../App/HybridFieldTools.swift#L26)). The exact same tool array streams via `SystemLanguageModel.default` ([`#L224-L237`](../App/HybridFieldTools.swift#L224-L237)) or `firebaseAI.geminiLanguageModel(name:)` ([`#L273-L286`](../App/HybridFieldTools.swift#L273-L286)).
- **Bridging the `LanguageModelSession` image `Attachment` gap:** Because `GeminiTranscriptTranslator` in SDK `13.1.1` rejects iOS 27 image `Attachment` segments inside `LanguageModelSession`, glared or low-confidence meter and chiller plates escalate to `firebaseAI.generativeModel` (`InlineDataPart` full plate + Vision ROI crop from [`App/LocalOCR.swift#L36`](../App/LocalOCR.swift#L36)) at [`App/HybridAI.swift#L366`](../App/HybridAI.swift#L366) and [`App/HybridAI.swift#L778`](../App/HybridAI.swift#L778).
- **Automatic Wi-Fi upgrade queue:** [`App/BenchmarkStore.swift#L44`](../App/BenchmarkStore.swift#L44) monitors connectivity with `NWPathMonitor`, and [`App/BenchmarkStore.swift#L573`](../App/BenchmarkStore.swift#L573) (`processWiFiQueue()`) upgrades queued offline scans automatically when signal returns.

## 2. Hybrid inference on Chrome Desktop Web (`firebase/ai` 13.4.0)

- **Shared limited-use client:** [`web/src/services/hybridAI.ts#L51-L54`](../web/src/services/hybridAI.ts#L51-L54) calls `getAI(app, { backend: new GoogleAIBackend(), useLimitedUseAppCheckTokens: true })`.
- **Streaming Executive Brief (`PREFER_ON_DEVICE`, `PREFER_IN_CLOUD`, `ONLY_ON_DEVICE`):** [`web/src/services/hybridAI.ts#L127-L130`](../web/src/services/hybridAI.ts#L127-L130) creates the model with `getGenerativeModel(ai, { mode: sdkMode, inCloudParams: { model: candidateModel } })`, streams chunks via `generateContentStream`, tracks on-device Gemini Nano download progress via `initializeDeviceModel`, and inspects `response.inferenceSource === InferenceSource.ON_DEVICE` at [`#L150`](../web/src/services/hybridAI.ts#L150).
- **Multimodal Chiller Nameplate Verification:** [`web/src/services/hybridAI.ts#L264-L286`](../web/src/services/hybridAI.ts#L264-L286) passes both `inCloudParams.generationConfig.responseSchema` (cloud JSON schema) and `onDeviceParams.promptOptions.responseConstraint` (Chrome Gemini Nano multimodal JSON constraint) to `getGenerativeModel`, reading `res.response.inferenceSource === InferenceSource.ON_DEVICE` at [`#L313`](../web/src/services/hybridAI.ts#L313).

## 3. Multimodal cloud compliance (`App/CloudComplianceService.swift`)

- **Dual limited-use backends:** [`App/CloudComplianceService.swift#L21`](../App/CloudComplianceService.swift#L21) (`.googleAI()`) and [`#L25`](../App/CloudComplianceService.swift#L25) (`.agentPlatform(location: "global")`), both with `useLimitedUseAppCheckTokens: true`.
- **Walkthrough Video & Snapshot Cross-Check:** [`App/CloudComplianceService.swift#L218-L297`](../App/CloudComplianceService.swift#L218-L297) uploads >14 MB videos to Cloud Storage and calls `agentPlatformAI.generativeModel` with `FileDataPart` ([`#L236`](../App/CloudComplianceService.swift#L236)), falls back to 20 extracted 1080p keyframes via `firebaseAI.generativeModel` ([`#L259`](../App/CloudComplianceService.swift#L259)), or sends inline MP4 + 5 sharp 1080p keyframes ([`#L288`](../App/CloudComplianceService.swift#L288)) under a strict JSON `Schema` returning `MM:SS` timestamps and 1-tap fixes.
- **Multi-Page LADWP & SoCalGas PDF Parser:** [`App/CloudComplianceService.swift#L432`](../App/CloudComplianceService.swift#L432) parses multi-SA PDFs inline (`<= 14 MB`) or via Cloud Storage `FileDataPart`, with automatic inline `googleAI` fallback at [`#L447`](../App/CloudComplianceService.swift#L447) (`<= 19 MB`). Applies `40x` CT multipliers, sums `SMALL + LARGE` compound water dials in `HCF = ccf`, and excludes `LASAN` Sewer/Fire charges.
- **RoomPlan Spatial Conditioning Classification:** [`App/CloudComplianceService.swift#L683`](../App/CloudComplianceService.swift#L683) (`classifySpatialZonesWithGemini`) anchors on metric RoomPlan LiDAR and CBC zone square footages ([`App/RoomPlanSpatialService.swift#L30`](../App/RoomPlanSpatialService.swift#L30)) to classify HVAC conditioning and carve out enclosed parking from ESPM GFA.
- **ASHRAE Level II ECM & Guideline 0.2 RCx Synthesis:** [`App/CloudComplianceService.swift#L943`](../App/CloudComplianceService.swift#L943) uses `ThinkingConfig(thinkingLevel: .high, includeThoughts: true)` with strict JSON `Schema` to synthesize prioritized retrofit and RCx schedules while preserving `ECM-PV`.

## 4. Gemini Live API (`LiveLadderSessionService` + 4 live tools)

- **Bidirectional audio/video session:** [`App/LiveLadderSessionService.swift#L117`](../App/LiveLadderSessionService.swift#L117) creates a limited-use client and [`#L125-L131`](../App/LiveLadderSessionService.swift#L125-L131) calls `ai.liveModel(modelName: candidate, generationConfig: liveConfig, tools: [.functionDeclarations(LiveLadderToolRouter.declarations)], ...)` + `model.connect(sessionResumption:)`.
- **Model failover:** Primary `gemini-3.1-flash-live-preview` from Remote Config with automatic fallback to `gemini-2.5-flash-native-audio-preview-12-2025` ([`App/LiveLadderSessionService.swift#L38`](../App/LiveLadderSessionService.swift#L38), [`#L115-L116`](../App/LiveLadderSessionService.swift#L115-L116)).
- **Real-time media and barge-in:** Streams 16 kHz mono Int16 PCM mic audio ([`#L277`](../App/LiveLadderSessionService.swift#L277)), 1 fps 768 px camera JPEG frames ([`#L374`](../App/LiveLadderSessionService.swift#L374)), and plays 24 kHz Float32 audio with hardware voice-chat AEC and interruption stop/resume ([`#L413-L421`](../App/LiveLadderSessionService.swift#L413-L421)).
- **4 live function declarations:** [`App/LiveLadderToolRouter.swift#L6-L62`](../App/LiveLadderToolRouter.swift#L6-L62) exposes `log_equipment`, `log_water_fixture`, `flag_rcx_issue`, and `get_remaining_site_checks`, dispatched in [`App/LiveLadderSessionService.swift#L467-L505`](../App/LiveLadderSessionService.swift#L467-L505).

## 5. Server Prompt Templates with automatic in-repo fallback

- **Template execution:** [`App/CloudComplianceService.swift#L521-L528`](../App/CloudComplianceService.swift#L521-L528) invokes `firebaseAI.templateGenerativeModel().generateContent(templateID: templateID, inputs: ...)` using Remote Config key `dqc_server_template_id` (`ebewe-espm-dqc-audit-v1`).
- **Template source:** [`prompts/ebewe-espm-dqc-audit-v1.md`](../prompts/ebewe-espm-dqc-audit-v1.md) documents the exact Handlebars template and console setup steps (summarized in [`prompts/README.md`](../prompts/README.md)).
- **Zero-breakage fallback:** If the template is not provisioned in a fresh clone, [`App/CloudComplianceService.swift#L554`](../App/CloudComplianceService.swift#L554) falls back automatically to `firebaseAI.generativeModel` with the identical prompt in [`App/Prompts.swift#L100`](../App/Prompts.swift#L100).

## 6. Google Maps Grounding and attribution UI compliance

- **Step 1 LA jurisdiction verification:** [`App/CloudComplianceService.swift#L752-L760`](../App/CloudComplianceService.swift#L752-L760) calls `firebaseAI.generativeModel(..., tools: [.googleMaps()], toolConfig: toolConfig)` anchored to Los Angeles coordinates (`34.0618, -118.3004`) and extracts `groundingMetadata.groundingChunks.compactMap(\.maps)` ([`#L765-L773`](../App/CloudComplianceService.swift#L765-L773)).
- **Step 3 Tier B rooftop solar fallback:** [`App/SolarScreeningService.swift#L95-L119`](../App/SolarScreeningService.swift#L95-L119) calls `ai.generativeModel(..., tools: [.googleMaps()], toolConfig: toolConfig)` without JSON mode (preventing HTTP 400 tool/schema conflicts) and extracts clickable Google Maps place URLs.
- **Required UI compliance:** [`App/FieldWalkUpgradeSections.swift#L77-L99`](../App/FieldWalkUpgradeSections.swift#L77-L99) (Step 1) and [`App/FieldWalkUpgradeSections.swift#L333-L355`](../App/FieldWalkUpgradeSections.swift#L333-L355) (Step 3) display the `"SOURCES FROM GOOGLE MAPS"` attribution label and clickable Google Maps links for every grounded place.

## 7. Google Search Grounding and `WKWebView` Search Suggestions compliance

- **Step 2D equipment specs and LADWP/SoCalGas rebates:** [`App/CloudComplianceService.swift#L818-L840`](../App/CloudComplianceService.swift#L818-L840) calls `firebaseAI.generativeModel(..., tools: [.googleSearch()])` and extracts both web source citations and `metadata?.searchEntryPoint?.renderedContent` ([`#L832`](../App/CloudComplianceService.swift#L832)).
- **Required Search Suggestions UI:** [`App/FieldWalkUpgradeSections.swift#L1031-L1035`](../App/FieldWalkUpgradeSections.swift#L1031-L1035) renders `searchEntryPoint.renderedContent` inside [`SearchSuggestionsWebView`](../App/FieldWalkUpgradeSections.swift#L1910-L1960) (`WKWebView`), opening tapped search links externally in Safari via `WKNavigationDelegate`.

## 8. Python Code Execution math verification

- **Live sandbox verification:** [`App/CloudComplianceService.swift#L1048-L1065`](../App/CloudComplianceService.swift#L1048-L1065) runs `firebaseAI.generativeModel(..., tools: [.codeExecution()])` with `ThinkingConfig(thinkingLevel: .high, includeThoughts: true)`, recomputing Site EUI, blended simple payback, 10-year NPV at 6%, interactive-effects caps, and LA EBEWE GHG reductions. Extracts both `ExecutableCodePart.code` and `CodeExecutionResultPart.output` for auditor review.

## 9. App Check limited-use tokens, Gen 2 Cloud Function, and Remote Config resilience

- **iOS App Check:** [`App/WattwalkApp.swift#L52`](../App/WattwalkApp.swift#L52) (`AppCheckDebugProviderFactory` in Debug) and [`#L54`](../App/WattwalkApp.swift#L54) (`ProductionAppCheckProviderFactory` -> `AppAttestProvider` with `DeviceCheckProvider` fallback in Release/TestFlight).
- **Web App Check:** [`web/src/services/firebase.ts#L71-L74`](../web/src/services/firebase.ts#L71-L74) (`ReCaptchaEnterpriseProvider`, `isTokenAutoRefreshEnabled: true`, localhost-only debug token guard).
- **Single-use Cloud Function protection:** [`App/SolarScreeningService.swift#L43-L47`](../App/SolarScreeningService.swift#L43-L47) fetches `AppCheck.appCheck().limitedUseToken()` and passes it in `X-Firebase-AppCheck`. [`functions/index.js#L24-L36`](../functions/index.js#L24-L36) enforces `getAppCheck().verifyToken(appCheckToken, { consume: true })` ([`#L31`](../functions/index.js#L31)) before querying the Google Solar API using the server-only `GOOGLE_SOLAR_API_KEY` secret.
- **Remote Config & automatic free-tier fallback:** [`App/RemoteConfigService.swift#L12-L29`](../App/RemoteConfigService.swift#L12-L29) and [`remoteconfig.template.json`](../remoteconfig.template.json) manage `cloud_model_name` (`gemini-4-neon`), `live_model_name` (`gemini-3.1-flash-live-preview`), `solar_function_url`, `dqc_server_template_id`, `local_confidence_threshold` (`82`), and prompt variants. Across iOS ([`App/HybridAI.swift#L14`](../App/HybridAI.swift#L14), [`App/CloudComplianceService.swift#L18`](../App/CloudComplianceService.swift#L18), [`#L71-L90`](../App/CloudComplianceService.swift#L71-L90)) and Web ([`web/src/services/hybridAI.ts#L40-L46`](../web/src/services/hybridAI.ts#L40-L46)), every Gemini 4 call falls back automatically to free-tier `gemini-4-hydrogen` if billing or quota on `gemini-4-neon` is unavailable.

## 10. Strict `ONLY_ON_DEVICE` privacy wall and security rules

- **Zero cloud imports:** [`App/PrivacyRedactor.swift#L1-L2`](../App/PrivacyRedactor.swift#L1-L2) imports only `Foundation` and `FoundationModels`.
- **Two-pass local scrub:** Deterministic regex ([`App/PrivacyRedactor.swift#L40`](../App/PrivacyRedactor.swift#L40)) strips PII before local `SystemLanguageModel.default` summarization, and re-scrubs the output ([`#L67`](../App/PrivacyRedactor.swift#L67)) before writing `bytesSentToCloud: 0` ([`#L109`](../App/PrivacyRedactor.swift#L109)).
- **Server-side rule enforcement:** [`firestore.rules#L19-L35`](../firestore.rules#L19-L35) enforces `request.resource.data.bytesSentToCloud == 0` ([`#L26`](../firestore.rules#L26)) and `allow update, delete: if false` ([`#L34`](../firestore.rules#L34)) on `privacyReceipts/{receiptId}`. [`storage.rules#L4-L22`](../storage.rules#L4-L22) scopes video and PDF uploads to `request.auth.uid == uid` under `50 MB`.

## 11. Verification and unit test proofs (`35/35` XCTests + Web build)

| Suite | Count | Verified Capabilities |
| --- | --- | --- |
| [`Tests/SmokeTests.swift`](../Tests/SmokeTests.swift) | 1 | Remote Config defaults (`gemini-4-neon`, `ebewe-espm-dqc-audit-v1`, threshold `82`). |
| [`Tests/EBEWERulesEngineTests.swift`](../Tests/EBEWERulesEngineTests.swift) | 10 | `T -> 999` ID normalization, low-occupancy non-exemption, 17-check DQC rules (`LA-WTR-01`, `LA-GAS-08`, `PM-GAP-01`, `PM-GFA-01`, `PM-PRK-01`, `PM-VAC-01`), `PrivacyRedactor` zero-PII / `bytesSentToCloud == 0`, demo fixtures, ESPM exports, offline sync queue. |
| [`Tests/ASHRAEAndSpatialTests.swift`](../Tests/ASHRAEAndSpatialTests.swift) | 7 | LAMC Table 91.9708.2 Phase II due dates, RoomPlan 2D Shoelace area math, parking carve-out, offline voice dictation, annualized Site EUI, pending video cross-check persistence, 3-page PDF + BuildingSync v2.5 XML. |
| [`Tests/Track1CaptureTests.swift`](../Tests/Track1CaptureTests.swift) | 5 | Chiller offline scan without fabrication, glared RTU queue, backwards-compatible decoding, Vision ROI crop (`croppedTextRegionJPEG`), single-retry `forceCloudUpgrade` guard. |
| [`Tests/Track2HybridToolsTests.swift`](../Tests/Track2HybridToolsTests.swift) | 4 | Non-PII `FieldAuditToolContext` isolation, offline streaming copilot, offline degradation in cloud mode, strict `ONLY_ON_DEVICE` non-escalation even while online. |
| [`Tests/Track3LiveLadderTests.swift`](../Tests/Track3LiveLadderTests.swift) | 5 | All 4 `LiveLadderToolRouter` functions + deduplication, Int16-to-Float32 24 kHz PCM math, safe session stop, string-encoded args & track filter, transcript chunk accumulation. |
| [`Tests/Track4SolarScreeningTests.swift`](../Tests/Track4SolarScreeningTests.swift) | 3 | Offline Tier C PV math + `ECM-PV` upsert preserving baseline ASHRAE measures, warehouse vs. office roof scaling + Remote Config defaults, Maps citations decoding. |
| [`web/`](../web/package.json) | Build | TypeScript strict compilation and production bundle (`cd web && npm run build`). |
