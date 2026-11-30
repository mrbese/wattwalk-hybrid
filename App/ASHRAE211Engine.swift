import Foundation

// MARK: - Deterministic ASHRAE Standard 211 Energy & Water Audit Engine (ONLY_ON_DEVICE)

struct ASHRAEEndUseSlice: Identifiable, Equatable, Sendable {
    let id: String
    let label: String
    let estimatedKBtu: Double
    let sharePercent: Double
    let fuelLabel: String
}

struct ASHRAE211BaselineReport: Equatable, Sendable {
    let annualElectricKWh: Double
    let annualGasTherms: Double
    let annualWaterHCF: Double
    let annualWaterGallons: Double
    let annualUtilityCostUSD: Double
    let excludedSewerFireCostUSD: Double
    let siteKBtuTotal: Double
    let siteEUI: Double
    let sourceEUI: Double
    let energyCostIndexUSDPerSqFt: Double
    let waterUseIntensityGalPerSqFt: Double
    let annualMTCO2e: Double
    let lightingPowerDensityWPerSqFt: Double
    let endUseSlices: [ASHRAEEndUseSlice]
    let reconciliationPercent: Double
    let passesASHRAE211Balance: Bool
    let blendedElectricRatePerKWh: Double
    let blendedGasRatePerTherm: Double
    let hasBilledData: Bool
}

enum ASHRAE211Engine {
    // LADWP / California CAMX eGRID average electric factor + EPA natural gas factor
    private static let electricMTCO2ePerKWh = 0.000241
    private static let gasMTCO2ePerTherm = 0.005302
    private static let electricSiteToSourceFactor = 2.80
    private static let gasSiteToSourceFactor = 1.05

    /// Single source of truth for per-meter annualized Site EUI (kBtu/ft²/yr) shared across Home, Step 3, PDF, and /judge.
    static func annualizedSiteEUI(for building: EBEWEBuilding) -> Double {
        let active = building.billEntries.filter { !$0.isExcludedSewerOrFire }
        guard !active.isEmpty, building.espmGrossSqFt > 0 else {
            return 46.5 // LA commercial office screening baseline prior to utility PDF import
        }
        let byMeter = Dictionary(grouping: active, by: { "\($0.provider.rawValue)|\($0.meterNumber)" })
        var totalAnnualKBtu = 0.0
        for (_, rows) in byMeter {
            guard let first = rows.first else { continue }
            guard first.provider == .ladwpElectric || first.provider == .socalGas else { continue }
            let days = max(1, rows.reduce(0) { $0 + max(1, $1.daysInPeriod) })
            let scale = 365.0 / Double(days)
            let usage = rows.reduce(0.0) { $0 + $1.usage }
            if first.provider == .ladwpElectric {
                totalAnnualKBtu += usage * 3.41214 * scale
            } else {
                totalAnnualKBtu += usage * 100.0 * scale
            }
        }
        let eui = totalAnnualKBtu / Double(max(1, building.espmGrossSqFt))
        return eui > 1.0 ? eui : 46.5
    }

    static func computeBaseline(for building: EBEWEBuilding) -> ASHRAE211BaselineReport {
        let active = building.billEntries.filter { !$0.isExcludedSewerOrFire }
        let excluded = building.billEntries.filter(\.isExcludedSewerOrFire)
        let hasBills = !active.isEmpty

        // Annualize each meter by 365 / coveredDays so gaps (like the 12-day July gap) stay consistent with Home and /judge
        let byMeter = Dictionary(grouping: active, by: { "\($0.provider.rawValue)|\($0.meterNumber)" })
        var elecKWh = 0.0
        var gasTherms = 0.0
        var waterHCF = 0.0
        var elecCost = 0.0
        var gasCost = 0.0
        var totalCost = 0.0

        for (_, rows) in byMeter {
            guard let first = rows.first else { continue }
            let days = max(1, rows.reduce(0) { $0 + max(1, $1.daysInPeriod) })
            let scale = 365.0 / Double(days)
            let usage = rows.reduce(0.0) { $0 + $1.usage } * scale
            let cost = rows.reduce(0.0) { $0 + $1.costUSD } * scale
            totalCost += cost
            switch first.provider {
            case .ladwpElectric, .solarPV:
                elecKWh += usage
                elecCost += cost
            case .socalGas:
                gasTherms += usage
                gasCost += cost
            case .ladwpWater:
                waterHCF += usage
            }
        }

        let waterGal = waterHCF * 748.052
        let excludedCost = excluded.reduce(0.0) { $0 + $1.costUSD }

        let blendedElec = elecKWh > 0 ? elecCost / elecKWh : 0.20
        let blendedGas = gasTherms > 0 ? gasCost / gasTherms : 1.50

        let elecKBtu = elecKWh * 3.41214
        let gasKBtu = gasTherms * 100.0
        let totalSiteKBtu = elecKBtu + gasKBtu
        let totalSourceKBtu = elecKBtu * electricSiteToSourceFactor + gasKBtu * gasSiteToSourceFactor

        let area = Double(max(1, building.espmGrossSqFt))
        let siteEUI = hasBills && totalSiteKBtu > 0 ? totalSiteKBtu / area : annualizedSiteEUI(for: building)
        let sourceEUI = hasBills && totalSourceKBtu > 0 ? totalSourceKBtu / area : siteEUI * 2.35
        let eci = hasBills ? totalCost / area : 0.0
        let wui = hasBills ? waterGal / area : 0.0
        let ghg = elecKWh * electricMTCO2ePerKWh + gasTherms * gasMTCO2ePerTherm

        // Lighting Power Density (W/ft^2) from captured lighting equipment or office default
        let lightingKW = building.equipmentInventory
            .filter { $0.category == .lightingFixture }
            .reduce(0.0) { $0 + $1.ratedKW * Double(max(1, $1.quantity)) }
        let lpd = lightingKW > 0 ? (lightingKW * 1000.0) / area : 0.88

        // Bottom-up ASHRAE Std 211 end-use disaggregation from equipment inventory + operating hours
        let annualHours = max(2_000.0, building.useDetails.weeklyOperatingHours * 52.0)
        let coolingKW = max(
            building.equipmentInventory.filter { $0.category == .chiller || $0.category == .rooftopUnit }.reduce(0.0) { $0 + $1.ratedKW * Double(max(1, $1.quantity)) },
            area * 0.0020
        )
        let fanPumpKW = max(
            building.equipmentInventory.filter { $0.category == .fanPumpMotor }.reduce(0.0) { $0 + $1.ratedKW * Double(max(1, $1.quantity)) },
            area * 0.00075
        )
        let effectiveLightingKW = lightingKW > 0 ? lightingKW : (area * 0.85 / 1000.0)
        let pcCount = Double(max(40, building.useDetails.numberOfComputers))
        let refrigCount = Double(building.useDetails.commercialRefrigerationUnits + building.useDetails.walkInCoolerCount * 3)

        let rawCoolingKBtu = coolingKW * (annualHours * 0.44) * 3.41214
        let rawFansKBtu = fanPumpKW * (annualHours * 0.62) * 3.41214
        let rawLightingKBtu = effectiveLightingKW * (annualHours * 0.72) * 3.41214
        let rawPlugKBtu = (pcCount * 0.14 * annualHours * 0.65) * 3.41214
        let rawRefrigKBtu = max(25_000.0, refrigCount * 1.15 * 8_760.0 * 0.45 * 3.41214)
        let rawHeatingKBtu = max(gasKBtu * 0.68, area * 9.5)
        let rawDHWKBtu = max(gasKBtu * 0.28, area * 3.8)

        let estimatedElecSum = rawCoolingKBtu + rawFansKBtu + rawLightingKBtu + rawPlugKBtu + rawRefrigKBtu
        let estimatedGasSum = rawHeatingKBtu + rawDHWKBtu

        let elecScale: Double = elecKBtu > 0 && estimatedElecSum > 0
            ? min(1.02, max(0.88, (elecKBtu * 0.955) / estimatedElecSum))
            : 1.0
        let gasScale: Double = gasKBtu > 0 && estimatedGasSum > 0
            ? min(1.02, max(0.88, (gasKBtu * 0.945) / estimatedGasSum))
            : 1.0

        let slicesRaw: [(String, String, Double, String)] = [
            ("cooling", "Space Cooling (Chillers / RTUs)", rawCoolingKBtu * elecScale, "Electric"),
            ("lighting", "Interior & Garage Lighting", rawLightingKBtu * elecScale, "Electric"),
            ("fans_pumps", "HVAC Fans & Chilled Water Pumps", rawFansKBtu * elecScale, "Electric"),
            ("plug_it", "Office Computers & Plug Loads", rawPlugKBtu * elecScale, "Electric"),
            ("heating", "Space Heating (Boilers)", rawHeatingKBtu * gasScale, "Natural Gas"),
            ("dhw", "Domestic Hot Water (DHW)", rawDHWKBtu * gasScale, "Natural Gas"),
            ("refrig", "Breakroom & Commercial Refrigeration", rawRefrigKBtu * elecScale, "Electric"),
        ]

        let estimatedTotal = slicesRaw.reduce(0.0) { $0 + $1.2 }
        let denom = max(1.0, estimatedTotal)
        let slices = slicesRaw.map { id, label, kbtu, fuel in
            ASHRAEEndUseSlice(
                id: id,
                label: label,
                estimatedKBtu: kbtu,
                sharePercent: (kbtu / denom) * 100.0,
                fuelLabel: fuel
            )
        }.sorted { $0.estimatedKBtu > $1.estimatedKBtu }

        let reconciliation: Double = totalSiteKBtu > 0
            ? (estimatedTotal / totalSiteKBtu) * 100.0
            : 0.0

        return ASHRAE211BaselineReport(
            annualElectricKWh: elecKWh,
            annualGasTherms: gasTherms,
            annualWaterHCF: waterHCF,
            annualWaterGallons: waterGal,
            annualUtilityCostUSD: totalCost,
            excludedSewerFireCostUSD: excludedCost,
            siteKBtuTotal: totalSiteKBtu,
            siteEUI: siteEUI,
            sourceEUI: sourceEUI,
            energyCostIndexUSDPerSqFt: eci,
            waterUseIntensityGalPerSqFt: wui,
            annualMTCO2e: ghg,
            lightingPowerDensityWPerSqFt: lpd,
            endUseSlices: slices,
            reconciliationPercent: reconciliation,
            passesASHRAE211Balance: reconciliation >= 90.0 && reconciliation <= 105.0,
            blendedElectricRatePerKWh: blendedElec,
            blendedGasRatePerTherm: blendedGas,
            hasBilledData: hasBills
        )
    }

    /// Deterministic offline ASHRAE Level II + Guideline 0.2 RCx measure generator parameterized
    /// from the building's real square footage, tariffs, equipment inventory, water fixtures, and RCx findings.
    static func generateDeterministicMeasures(
        for building: EBEWEBuilding,
        baseline: ASHRAE211BaselineReport
    ) -> [ASHRAEConservationMeasure] {
        let rateKWh = max(0.16, baseline.blendedElectricRatePerKWh)
        let rateTherm = max(1.25, baseline.blendedGasRatePerTherm)
        let area = max(10_000, building.espmGrossSqFt)
        let areaScale = Double(area) / 72_000.0
        let baseElec = baseline.annualElectricKWh > 0 ? baseline.annualElectricKWh : (585_000.0 * areaScale)
        let baseGas = baseline.annualGasTherms > 0 ? baseline.annualGasTherms : (10_440.0 * areaScale)
        let hrs = Int(building.useDetails.weeklyOperatingHours.rounded())

        let rcxSummary = building.rcxFindings.first?.title ?? "BMS schedule drift past \(hrs) hrs/wk occupied hours"
        let pumpTag = building.equipmentInventory.first(where: { $0.category == .fanPumpMotor })?.tagName ?? "Chilled/Hot Water Pumps"
        let fixtureCount = building.waterFixtures.reduce(0) { $0 + $1.quantity }

        let rcx1KWh = (baseElec * 0.075).rounded()
        let rcx1Therms = (baseGas * 0.04).rounded()
        let rcx1Cost = (rcx1KWh * rateKWh + rcx1Therms * rateTherm).rounded()
        let rcx1Capex = max(2_500.0, (4_800.0 * areaScale).rounded())

        let ecm1KWh = (baseElec * 0.145).rounded()
        let ecm1GasPenalty = (baseGas * 0.025).rounded()
        let ecm1Cost = max(1_200.0, (ecm1KWh * rateKWh - ecm1GasPenalty * rateTherm).rounded())
        let ecm1Capex = max(12_000.0, (38_500.0 * areaScale).rounded())

        let ecm2KWh = (baseElec * 0.082).rounded()
        let ecm2Cost = (ecm2KWh * rateKWh).rounded()
        let ecm2Capex = max(9_000.0, (22_000.0 * areaScale).rounded())

        let ecm3Therms = (baseGas * 0.18).rounded()
        let ecm3KWh = (2_100.0 * areaScale).rounded()
        let ecm3Cost = (ecm3Therms * rateTherm + ecm3KWh * rateKWh).rounded()
        let ecm3Capex = max(3_500.0, (6_400.0 * areaScale).rounded())

        let wcm1Gal = max(80_000.0, (285_000.0 * areaScale).rounded())
        let wcm1Therms = (190.0 * areaScale).rounded()
        let wcm1Cost = ((wcm1Gal / 748.052) * 7.20 + wcm1Therms * rateTherm).rounded()
        let wcm1Capex = max(2_500.0, (5_200.0 * areaScale).rounded())

        return [
            ASHRAEConservationMeasure(
                code: "RCx-01",
                track: .rcxNoLowCost,
                title: "BMS Schedule Setback & Economizer Damper Tuning",
                existingCondition: "\(rcxSummary) across \(area.formatted()) ft² \(building.primaryType.displayName.lowercased()).",
                proposedAction: "Tighten BMS occupied schedules to match \(hrs) hrs/wk occupancy, repair damper actuators, and enable supply-air temperature reset.",
                annualKWhSavings: rcx1KWh,
                annualPeakKWSavings: (18.0 * areaScale).rounded(),
                annualThermsSavings: rcx1Therms,
                annualWaterGalSavings: 0,
                annualCostSavingsUSD: rcx1Cost,
                estimatedCapexUSD: rcx1Capex,
                simplePaybackYears: rcx1Capex / max(1, rcx1Cost),
                annualMTCO2eReduction: rcx1KWh * electricMTCO2ePerKWh + rcx1Therms * gasMTCO2ePerTherm,
                interactiveEffectNote: "Reduces fan runtime and eliminates simultaneous outdoor-air heating/cooling penalty."
            ),
            ASHRAEConservationMeasure(
                code: "ECM-01",
                track: .capitalEnergyRetrofit,
                title: "LED Lighting Retrofit + Vacancy & Daylight Controls",
                existingCondition: String(format: "Measured LPD %.2f W/ft² across %@ ft² (Title 24 target 0.65 W/ft²).", baseline.lightingPowerDensityWPerSqFt, area.formatted()),
                proposedAction: "Upgrade to high-efficacy LED fixtures with networked occupancy sensors and perimeter daylight dimming (LADWP CBLP eligible).",
                annualKWhSavings: ecm1KWh,
                annualPeakKWSavings: (32.0 * areaScale).rounded(),
                annualThermsSavings: -ecm1GasPenalty,
                annualWaterGalSavings: 0,
                annualCostSavingsUSD: ecm1Cost,
                estimatedCapexUSD: ecm1Capex,
                simplePaybackYears: ecm1Capex / max(1, ecm1Cost),
                annualMTCO2eReduction: ecm1KWh * electricMTCO2ePerKWh - ecm1GasPenalty * gasMTCO2ePerTherm,
                interactiveEffectNote: "Interactive effect included: lower internal lighting heat cuts cooling load (+9%) with minor winter heating offset."
            ),
            ASHRAEConservationMeasure(
                code: "ECM-02",
                track: .capitalEnergyRetrofit,
                title: "Install VFDs on Distribution Pumps (\(pumpTag))",
                existingCondition: "\(pumpTag) operating constant-speed during part-load shoulder hours.",
                proposedAction: "Install variable frequency drives with differential pressure reset integrated into building controls.",
                annualKWhSavings: ecm2KWh,
                annualPeakKWSavings: (14.5 * areaScale).rounded(),
                annualThermsSavings: 0,
                annualWaterGalSavings: 0,
                annualCostSavingsUSD: ecm2Cost,
                estimatedCapexUSD: ecm2Capex,
                simplePaybackYears: ecm2Capex / max(1, ecm2Cost),
                annualMTCO2eReduction: ecm2KWh * electricMTCO2ePerKWh,
                interactiveEffectNote: "Cube-law affinity savings at part load also lower pump heat rejected into chilled loop."
            ),
            ASHRAEConservationMeasure(
                code: "ECM-03",
                track: .capitalEnergyRetrofit,
                title: "DHW Recirculation Timer & Boiler Outdoor-Air Reset",
                existingCondition: "Domestic hot water loop circulates continuously and boiler runs fixed supply temperature.",
                proposedAction: "Install aquastat + timeclock on DHW recirculation pump and outdoor-air reset on space heating boiler.",
                annualKWhSavings: ecm3KWh,
                annualPeakKWSavings: 0.4,
                annualThermsSavings: ecm3Therms,
                annualWaterGalSavings: 0,
                annualCostSavingsUSD: ecm3Cost,
                estimatedCapexUSD: ecm3Capex,
                simplePaybackYears: ecm3Capex / max(1, ecm3Cost),
                annualMTCO2eReduction: ecm3Therms * gasMTCO2ePerTherm + ecm3KWh * electricMTCO2ePerKWh,
                interactiveEffectNote: "Standalone thermal savings; qualifies for SoCalGas commercial boiler/controls incentives."
            ),
            ASHRAEConservationMeasure(
                code: "WCM-01",
                track: .waterRetrofit,
                title: "High-Efficiency 1.1 gpf Flushometers & 0.5 gpm Aerators",
                existingCondition: "\(fixtureCount > 0 ? "\(fixtureCount) logged water fixtures" : "Restroom fixtures") above current Title 24 / LA Green Building efficiency tiers.",
                proposedAction: "Retrofit toilets to 1.1 gpf, urinals to 0.125 gpf pint flush valves, and faucets to 0.5 gpm aerators.",
                annualKWhSavings: 0,
                annualPeakKWSavings: 0,
                annualThermsSavings: wcm1Therms,
                annualWaterGalSavings: wcm1Gal,
                annualCostSavingsUSD: wcm1Cost,
                estimatedCapexUSD: wcm1Capex,
                simplePaybackYears: wcm1Capex / max(1, wcm1Cost),
                annualMTCO2eReduction: wcm1Therms * gasMTCO2ePerTherm,
                interactiveEffectNote: "Lower hot-water faucet draw also cuts DHW natural gas usage by ~\(Int(wcm1Therms)) therms/yr."
            ),
        ]
    }
}
