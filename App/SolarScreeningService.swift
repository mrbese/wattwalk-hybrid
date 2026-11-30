import CoreLocation
import FirebaseAILogic
import FirebaseAppCheck
import FirebaseCore
import Foundation
import OSLog

/// 3-tier Hybrid Rooftop Solar & Footprint Screening:
/// - Tier A: App-Check-protected Cloud Function proxy to Google Maps Solar API (when solar_function_url is configured).
/// - Tier B: Firebase AI Logic Gemini + Google Maps grounding (without JSON mode to avoid 400 errors) + LA NREL PVWatts math.
/// - Tier C: Deterministic $0 offline LA commercial rooftop PV screening model.
@MainActor
enum SolarScreeningService {
    private static let logger = Logger(subsystem: "co.wattwalk", category: "solar-screening")

    private struct SolarCloudFunctionResponse: Decodable {
        let roofGroundAreaSqFt: Int
        let maxArrayAreaSqFt: Int
        let maxArrayPanelsCount: Int
        let maxSunshineHoursPerYear: Double
        let yearlyEnergyDcKWh: Double
        let carbonOffsetKgPerMWh: Double
        let imageryQuality: String
        let imageryDate: String
    }

    static func screenRooftop(
        building: EBEWEBuilding,
        isOnline: Bool
    ) async -> SolarRooftopAssessment {
        let clock = ContinuousClock()
        let start = clock.now
        let baseline = deterministicFootprintAndPV(for: building)

        // Tier A: Optional live Google Maps Solar API Cloud Function protected by App Check
        let functionURLString = RemoteConfigService.shared.solarFunctionURL
        if isOnline,
           FirebaseApp.app() != nil,
           !functionURLString.isEmpty,
           let url = URL(string: functionURLString)
        {
            do {
                let token = try await AppCheck.appCheck().limitedUseToken()
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue(token.token, forHTTPHeaderField: "X-Firebase-AppCheck")
                request.httpBody = try JSONSerialization.data(withJSONObject: [
                    "address": building.address,
                    "postalCode": building.postalCode,
                ])

                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    let decoded = try JSONDecoder().decode(SolarCloudFunctionResponse.self, from: data)
                    let usableSqFt = max(400, decoded.maxArrayAreaSqFt > 0 ? decoded.maxArrayAreaSqFt : Int(Double(decoded.roofGroundAreaSqFt) * 0.56))
                    let panels = max(12, decoded.maxArrayPanelsCount)
                    let kwDC = Double(panels) * 0.415
                    let annualAC = (decoded.yearlyEnergyDcKWh > 0 ? decoded.yearlyEnergyDcKWh * 0.78 : kwDC * 1_620.0).rounded()
                    let co2MT = annualAC * (max(180.0, decoded.carbonOffsetKgPerMWh) / 1_000_000.0)
                    let summary = "Google Solar API (\(decoded.imageryQuality), \(decoded.imageryDate)): \(decoded.roofGroundAreaSqFt.formatted()) ft2 satellite roof footprint, \(Int(decoded.maxSunshineHoursPerYear.rounded())) peak sun hrs/yr."

                    return SolarRooftopAssessment(
                        assessedAt: Date(),
                        roofGroundAreaSqFt: max(800, decoded.roofGroundAreaSqFt),
                        estimatedStories: baseline.stories,
                        cbcImpliedFootprintSqFt: baseline.cbcImpliedFootprintSqFt,
                        usableSolarAreaSqFt: usableSqFt,
                        maxPanelCount: panels,
                        systemCapacityKWdc: (kwDC * 10).rounded() / 10,
                        annualEnergyAcKWh: annualAC,
                        annualCarbonOffsetMTCO2e: (co2MT * 10).rounded() / 10,
                        siteContextSummary: summary,
                        mapsCitationsCount: 1,
                        sourceLabel: "Google Solar API (Cloud Function)",
                        telemetry: InferenceTelemetry(
                            taskName: "Rooftop Solar Screening",
                            routingMode: .preferInCloud,
                            engine: .cloudGemini,
                            modelName: "solar.googleapis.com",
                            latencyMs: elapsedMs(since: start, clock: clock),
                            costLabel: "~$0.01",
                            fallbackReason: "App-Check-enforced Cloud Function",
                            upgradedFromLocal: false
                        )
                    )
                }
            } catch {
                logger.info("Solar Cloud Function unavailable, falling back to Maps Grounding: \(error.localizedDescription, privacy: .public)")
            }
        }

        // Tier B: Default Online Zero-Key Path via Firebase AI Logic Google Maps Grounding (NO JSON schema to avoid 400!)
        if isOnline, FirebaseApp.app() != nil {
            let ai = FirebaseAI.firebaseAI(backend: .googleAI(), useLimitedUseAppCheckTokens: true)
            let laCoord = CLLocationCoordinate2D(latitude: 34.0618, longitude: -118.3004)
            let toolConfig = ToolConfig(retrievalConfig: RetrievalConfig(location: laCoord, languageCode: "en_US"))
            let primary = RemoteConfigService.shared.cloudModelName
            let fallback = HybridAI.fallbackCloudModelName
            let candidates = primary == fallback ? [primary] : [primary, fallback]

            for candidate in candidates {
                do {
                    let model = ai.generativeModel(
                        modelName: candidate,
                        generationConfig: GenerationConfig(
                            maxOutputTokens: nil,
                            thinkingConfig: ThinkingConfig(thinkingLevel: .low)
                        ),
                        tools: [.googleMaps()],
                        toolConfig: toolConfig
                    )
                    let response = try await model.generateContent(Prompts.solarScreeningPrompt(building: building))
                    let summary = CloudComplianceService.sanitizeMarkdownProse(response.text ?? "")
                    let mapChunks = (response.candidates.first?.groundingMetadata?.groundingChunks ?? []).compactMap(\.maps)
                    let linkedPlaces = mapChunks.compactMap { chunk -> (title: String, url: String)? in
                        guard let urlStr = chunk.url?.absoluteString else { return nil }
                        return (CloudComplianceService.sanitizedMapsCitationTitle(chunk.title, fallback: building.address), urlStr)
                    }
                    if !summary.isEmpty {
                        return SolarRooftopAssessment(
                            assessedAt: Date(),
                            roofGroundAreaSqFt: baseline.roofSqFt,
                            estimatedStories: baseline.stories,
                            cbcImpliedFootprintSqFt: baseline.cbcImpliedFootprintSqFt,
                            usableSolarAreaSqFt: baseline.usableSqFt,
                            maxPanelCount: baseline.panels,
                            systemCapacityKWdc: baseline.kwDC,
                            annualEnergyAcKWh: baseline.annualAC,
                            annualCarbonOffsetMTCO2e: baseline.co2MT,
                            siteContextSummary: summary,
                            mapsCitationsCount: mapChunks.count,
                            mapsPlaceTitles: linkedPlaces.map(\.title),
                            mapsPlaceURLs: linkedPlaces.map(\.url),
                            sourceLabel: "Google Maps Grounding + LA NREL PV",
                            telemetry: InferenceTelemetry(
                                taskName: "Rooftop Solar Screening",
                                routingMode: .onlyInCloud,
                                engine: .cloudGemini,
                                modelName: candidate,
                                latencyMs: elapsedMs(since: start, clock: clock),
                                costLabel: "~$0.002",
                                fallbackReason: "Grounded via Google Maps (\(mapChunks.count) citation\(mapChunks.count == 1 ? "" : "s")) + 20% LAFD setback",
                                upgradedFromLocal: false
                            )
                        )
                    }
                } catch {
                    logger.info("Maps solar grounding failed on \(candidate, privacy: .public): \(error.localizedDescription, privacy: .public)")
                }
            }
        }

        // Tier C: Deterministic $0 Offline LA Commercial Rooftop PV Model
        return SolarRooftopAssessment(
            assessedAt: Date(),
            roofGroundAreaSqFt: baseline.roofSqFt,
            estimatedStories: baseline.stories,
            cbcImpliedFootprintSqFt: baseline.cbcImpliedFootprintSqFt,
            usableSolarAreaSqFt: baseline.usableSqFt,
            maxPanelCount: baseline.panels,
            systemCapacityKWdc: baseline.kwDC,
            annualEnergyAcKWh: baseline.annualAC,
            annualCarbonOffsetMTCO2e: baseline.co2MT,
            siteContextSummary: "Offline LA Climate Zone 9 commercial PV screening: \(baseline.roofSqFt.formatted()) ft2 roof footprint (~1 story per \(baseline.stories) floors), 20% LAFD fire-access setback, 0.78 DC-to-AC derate, 1,620 kWh/kW-yr yield.",
            mapsCitationsCount: 0,
            sourceLabel: "Offline LA PV Model ($0)",
            telemetry: InferenceTelemetry(
                taskName: "Rooftop Solar Screening",
                routingMode: .preferOnDevice,
                engine: .localVisionAndRules,
                modelName: "LA NREL PVWatts Rules",
                latencyMs: elapsedMs(since: start, clock: clock),
                costLabel: "$0",
                fallbackReason: isOnline ? "Firebase unavailable; used deterministic LA solar rules" : "offline in field; computed $0 local rooftop PV estimate",
                upgradedFromLocal: false
            )
        )
    }

    static func buildSolarPVMeasure(
        from assessment: SolarRooftopAssessment,
        building: EBEWEBuilding,
        baseline: ASHRAE211BaselineReport
    ) -> ASHRAEConservationMeasure {
        let rateKWh = max(0.16, baseline.blendedElectricRatePerKWh)
        let annualKWh = assessment.annualEnergyAcKWh
        let annualSavings = (annualKWh * rateKWh).rounded()
        let grossCapex = (assessment.systemCapacityKWdc * 1_000.0 * 2.85).rounded()
        let netCapexAfterITC = (grossCapex * 0.70).rounded()
        let payback = netCapexAfterITC / max(1.0, annualSavings)

        return ASHRAEConservationMeasure(
            code: "ECM-PV",
            track: .capitalEnergyRetrofit,
            title: String(format: "Rooftop Solar PV Array (%.1f kWdc / %d Panels)", assessment.systemCapacityKWdc, assessment.maxPanelCount),
            existingCondition: "Unshaded \(assessment.roofGroundAreaSqFt.formatted()) ft2 roof deck at \(building.address) currently 100% grid-supplied.",
            proposedAction: "Install ballasted commercial PV across \(assessment.usableSolarAreaSqFt.formatted()) ft2 usable roof (preserving 20% LAFD setback & HVAC clearance); CapEx reflects 30% Federal ITC.",
            annualKWhSavings: annualKWh,
            annualPeakKWSavings: (assessment.systemCapacityKWdc * 0.62).rounded(),
            annualThermsSavings: 0,
            annualWaterGalSavings: 0,
            annualCostSavingsUSD: annualSavings,
            estimatedCapexUSD: netCapexAfterITC,
            simplePaybackYears: (payback * 10).rounded() / 10,
            annualMTCO2eReduction: assessment.annualCarbonOffsetMTCO2e,
            interactiveEffectNote: "Reduces net grid import and peak demand charges; configure EPA ESPM Solar Dual-Meter / Net-Meter mode in Step 1."
        )
    }

    /// Inserts or updates ECM-PV without wiping out the 5 baseline ASHRAE Level II measures (P1-4 fix).
    static func upsertSolarMeasure(
        into building: inout EBEWEBuilding,
        assessment: SolarRooftopAssessment
    ) {
        let baseline = ASHRAE211Engine.computeBaseline(for: building)
        if building.ashraeMeasures.isEmpty {
            building.ashraeMeasures = ASHRAE211Engine.generateDeterministicMeasures(for: building, baseline: baseline)
        }
        let pvMeasure = buildSolarPVMeasure(from: assessment, building: building, baseline: baseline)
        if let idx = building.ashraeMeasures.firstIndex(where: { $0.code == "ECM-PV" }) {
            building.ashraeMeasures[idx] = pvMeasure
        } else {
            building.ashraeMeasures.append(pvMeasure)
        }
    }

    private static func deterministicFootprintAndPV(for building: EBEWEBuilding) -> (
        stories: Int,
        cbcImpliedFootprintSqFt: Int,
        roofSqFt: Int,
        usableSqFt: Int,
        panels: Int,
        kwDC: Double,
        annualAC: Double,
        co2MT: Double
    ) {
        let cbc = max(7_500, building.cbcGrossSqFt)
        let stories: Int = {
            switch building.primaryType {
            case .office, .hotel, .mixedUse:
                return cbc >= 60_000 ? 4 : (cbc >= 30_000 ? 3 : 2)
            case .multifamily:
                return cbc >= 50_000 ? 4 : 3
            case .warehouse, .retail, .standaloneParking:
                return cbc >= 80_000 ? 2 : 1
            }
        }()
        let footprint = Int((Double(cbc) / Double(stories)).rounded())
        let roofSqFt = max(2_500, footprint)
        // Reserve 20% LAFD fire-access setback + 24% rooftop HVAC/parapet clearance -> 56% net solar deck
        let usableSqFt = Int((Double(roofSqFt) * 0.56).rounded())
        // ~21.5 sq ft per 415W commercial panel -> ~19.3 Wdc/sq ft usable
        let panels = max(18, Int((Double(usableSqFt) / 21.5).rounded()))
        let kwDC = ((Double(panels) * 0.415) * 10).rounded() / 10
        // LA Climate Zone 9 commercial PV yield (~1,620 AC kWh/kWdc-yr after 0.78 DC-to-AC derate)
        let annualAC = (kwDC * 1_620.0).rounded()
        let co2MT = ((annualAC * 0.000285) * 10).rounded() / 10
        return (stories, footprint, roofSqFt, usableSqFt, panels, kwDC, annualAC, co2MT)
    }

    private static func elapsedMs(
        since start: ContinuousClock.Instant,
        clock: ContinuousClock
    ) -> Int {
        let duration = start.duration(to: clock.now)
        let ms = Int(duration.components.seconds * 1_000)
            + Int(duration.components.attoseconds / 1_000_000_000_000_000)
        return max(1, ms)
    }
}
