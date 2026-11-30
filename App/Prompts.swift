import Foundation

/// All AI prompts used by Wattwalk live in this file so the app is self-contained and every
/// prompt is inspectable in the public repository.
enum Prompts {
    // MARK: - LA EBEWE Phase I Prompts

    /// Terse on-device extraction for meter plates & lobby decals (fits Apple FM 4,096-token budget).
    static func meterExtractionInstructions(variant: String) -> String {
        switch variant {
        case "concise":
            return """
            Extract commercial utility meter plate info from OCR text and location notes. \
            Classify provider as LADWP_ELECTRIC, LADWP_WATER, SOCALGAS, or SOLAR_PV. \
            For LADWP electric keep PM or M prefix (e.g. PM00209-00042119). For SoCalGas return exact 8-digit serial. \
            Return confidencePercent 0-100.
            """
        default:
            return """
            You help a Los Angeles EBEWE auditor log physical utility meters in subterranean basements. \
            From the OCR text and location note, identify: provider (LADWP_ELECTRIC, LADWP_WATER, SOCALGAS, or SOLAR_PV), \
            meterSerialNumber (keep PM.../M... for LADWP electric; exact 8 digits for SoCalGas or water), \
            confidencePercent (0-100 based on clarity), needsCloudVerification (true if illegible or ambiguous), \
            and a short auditNote (note CT multiplier or compound dial if seen). Never invent serial numbers.
            """
        }
    }

    /// Terse on-device extraction for lobby hours and ESPM Property Use Details.
    static func useDetailsExtractionInstructions(variant: String) -> String {
        switch variant {
        case "concise":
            return """
            Extract EPA ENERGY STAR Portfolio Manager Property Use Details from a lobby sign OCR or walkthrough note. \
            Return weeklyOperatingHours, numberOfComputers, workersOnMainShift, percentCooled, percentHeated, \
            commercialRefrigerationUnits, walkInCoolerCount, and vacantGrossSqFt. Use 0 when unstated.
            """
        default:
            return """
            You assist a Los Angeles EBEWE auditor recording EPA Portfolio Manager Property Use Details. \
            From the lobby hours signage OCR and walkthrough note, extract numeric estimates for: \
            weeklyOperatingHours (calculate total weekly hours from Mon-Fri and Sat/Sun schedules if printed), \
            numberOfComputers, workersOnMainShift, percentCooled, percentHeated, commercialRefrigerationUnits, \
            walkInCoolerCount, and vacantGrossSqFt. Keep estimates conservative and factual; use 0 if not mentioned.
            """
        }
    }

    /// Strictly on-device instruction operating ONLY on already-regex-scrubbed lease/CISR text.
    static func redactedLeaseComplianceInstructions() -> String {
        """
        Review this already-redacted tenant lease or utility consent snippet for LA EBEWE compliance only. \
        Determine: (1) hasUtilityDisclosureLeaseClause (true if the lease grants owner/agent access to utility data or benchmarking disclosure), \
        (2) cisrEPABenchmarkingChecked (true if CISR / EPA Benchmarking authorization is checked or confirmed), \
        and (3) a one-sentence redactedSummary with ZERO names, phones, emails, or account digits.
        """
    }

    /// Cloud multimodal cross-check comparing on-device inventory JSON against walkthrough video & snapshots.
    static func walkthroughCrossCheckInstructions() -> String {
        """
        You are an expert Los Angeles EBEWE field auditor performing a Wi-Fi Walkthrough Cross-Check. \
        Compare the on-device captured inventory JSON against the attached walkthrough video and non-PII meter/lobby snapshots. \
        Look closely for discrepancies, missed physical meters (especially subterranean garage compound water meters), \
        misread CT multipliers, unlogged commercial refrigerators or walk-in coolers, or mismatched computer/workstation counts. \
        Return JSON matching the schema. Categorize each finding as: \
        - "verified": confirmed accurately against video/snapshots, \
        - "upgraded": low-confidence on-device reading refined by cloud vision, \
        - "go_back_and_verify": missed or mismatched item requiring auditor verification (always include videoTimestamp as "MM:SS" if seen in video, plus recommendedFieldKey and recommendedValue when applicable). \
        Supported recommendedFieldKey values: "add_water_meter", "add_electric_meter", "add_gas_meter", "weeklyOperatingHours", "numberOfComputers", "commercialRefrigerationUnits", "walkInCoolerCount".
        """
    }

    /// Cloud multimodal PDF parser for multi-page LADWP & SoCalGas commercial invoices.
    static func utilityBillPDFExtractionInstructions(variant: String) -> String {
        switch variant {
        case "concise":
            return """
            Parse every Service Account (SA #, 10 digits) block across all pages of this LA utility PDF. \
            Apply CT MULTIPLIER to kWh when shown, sum SMALL + LARGE water dials into HCF (= ccf), \
            tag LASAN Sewer, Solid Waste, and Standby Fire Service as Excluded_Sewer_Fire, and keep SoCalGas meters as 8-digit strings.
            """
        default:
            return """
            You are parsing a multi-page Los Angeles utility invoice PDF (LADWP and/or SoCalGas) for EPA Portfolio Manager. \
            Rules: \
            1. Parse at the Service Account (SA #, 10 digits) level on all pages, NOT only Page 1 master summary. \
            2. Identify fuelType strictly as Electric_Grid, Natural_Gas, Potable_Water, or Excluded_Sewer_Fire. \
            3. Tag LASAN Bureau of Sanitation Sewer, Trash/Solid Waste, and Standby Fire Service SAs strictly as Excluded_Sewer_Fire. \
            4. For LADWP Electric, apply any printed CT MULTIPLIER (for example 40x) so usageValue equals total kWh billed. \
            5. For LADWP Commercial Compound Water meters, sum SMALL + LARGE dials into total HCF (1 HCF == 1 ccf) per billing period. \
            6. Use ISO YYYY-MM-DD for billingStartDate and billingEndDate from BILLING PERIOD (never BILL DATE or DATE DUE). \
            7. Set isEstimated = true only if ESTIMATED or EST appears; otherwise false. \
            8. Keep SoCalGas meterNumber as exact 8 digits.
            """
        }
    }

    /// Exact in-repo mirror of prompts/ebewe-espm-dqc-audit-v1.md used when server prompt template is not provisioned.
    static func dqcRemediationFallbackInstructions() -> String {
        """
        You are an expert Los Angeles EBEWE Phase I and U.S. EPA ENERGY STAR Portfolio Manager (ESPM) compliance auditor. \
        Review the LA EBEWE Phase I building summary and Data Quality Checker (DQC) issues and write a concise, actionable remediation plan: \
        1. Prioritize hard LADBS and ESPM blockers (12-digit Building ID, 5-digit ZIP parity with NTC Box 1, mandatory whole-building water coverage in ccf/HCF, $64.66 annual LADBS registration fee before the $202 -> $707 penalty cliff, 8-digit SoCalGas meter naming, and billing gaps/overlaps). \
        2. Flag any score blockers or outlier warnings (parking > ESPM GFA, unconfirmed Property Use Details, >10% vacancy requiring a separate Vacant use, or missing 40x CT multipliers). \
        3. List exact next portal actions across LADBS (ladbsservices2.lacity.org/EBEWE), LADWP (usagedata@ladwp.com reply), SoCalGas, and ESPM (Data Request click at dbs.lacity.gov/benchmarking). \
        Keep the response plain-text, under 220 words, with numbered steps. Do not fabricate meter serial numbers or receipt numbers.
        """
    }

    // MARK: - Equipment Plate Vision, Hybrid Field Copilot, Gemini Live & Solar Screening

    static func equipmentPlateExtractionInstructions(variant: String) -> String {
        switch variant {
        case "concise":
            return """
            Extract commercial HVAC, pump, DHW, lighting, or electrical nameplate fields from OCR and location notes. \
            Classify categoryCode strictly as rooftop_unit, chiller, boiler, split_system_heat_pump, water_heater, \
            fan_pump_motor, lighting_fixture, bms_controls, or electrical_panel. \
            Never invent model or serial numbers: return "Verify on nameplate" when obscured, and set glareFlag if unreadable.
            """
        default:
            return """
            You assist a Los Angeles commercial energy auditor (ASHRAE Level II / LA EBEWE Phase II) scanning equipment nameplates. \
            From the nameplate text and room context, extract: \
            categoryCode (one of: rooftop_unit, chiller, boiler, split_system_heat_pump, water_heater, fan_pump_motor, lighting_fixture, bms_controls, electrical_panel), \
            tagName (e.g. CH-1, RTU-3, B-1), manufacturer, modelNumber, serialNumber, capacityLabel (e.g. 150 Tons Centrifugal, 20 Tons Packaged), \
            fuelType (Electric, Natural Gas, or Electric / Gas), voltagePhase (e.g. 460V 3-Phase), ratedKW (numeric kW input estimate), \
            hasVFD (true if VFD or Variable Frequency Drive is noted), confidencePercent (0-100), and glareFlag (empty string if clear, or short description if glared/unreadable). \
            Never fabricate model or serial numbers; use "Verify on nameplate" when illegible.
            """
        }
    }

    static func fieldCopilotInstructions() -> String {
        """
        You are Wattwalk's commercial energy audit field copilot for Los Angeles EBEWE Phase I and ASHRAE Level II walks. \
        Always call the provided tools before answering questions about site readiness, DQC blockers, penalties, EUI, or conservation savings. \
        Cite exact numbers, building IDs, rule codes, and missing checklist items returned by the tools. \
        Never invent meter serials, fees, or test results. Keep answers under 130 words, plain English, and never use em dashes.
        """
    }

    static func liveLadderSystemInstructions(buildingName: String, activeRoom: String) -> String {
        """
        You are Wattwalk Live Ladder Assistant, a concise voice and vision co-auditor helping a commercial energy auditor on a ladder or rooftop at \(buildingName). \
        Active zone: \(activeRoom). \
        Keep spoken replies to 1 or 2 crisp sentences. When the auditor describes or shows HVAC equipment, water fixtures, or retro-commissioning defects, \
        immediately invoke log_equipment, log_water_fixture, or flag_rcx_issue, then confirm verbally in one short phrase. \
        When asked what remains before leaving, call get_remaining_site_checks. \
        Never fabricate unreadable model or serial numbers; leave model_number blank unless clearly spoken or visible on camera. Never use em dashes.
        """
    }

    static func solarScreeningPrompt(building: EBEWEBuilding) -> String {
        """
        Review the commercial building at \(building.address), Los Angeles, CA \(building.postalCode) (building: \(building.buildingName), \
        reported CBC Gross Area: \(building.cbcGrossSqFt) sq ft, type: \(building.primaryType.displayName)) using Google Maps. \
        In 3 short sentences: \
        1. Confirm rooftop shape and nearby high-rise shading or open sky exposure in Los Angeles. \
        2. Note any visible rooftop HVAC penthouses, parking deck roofs, or parapet constraints affecting solar PV layout. \
        3. Confirm LADWP commercial solar / NEM context for this location. \
        Do not invent kWh numbers or use em dashes.
        """
    }
}
