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

    // MARK: - Legacy Prompts (Removed in Task 6 once legacy views are deleted)

    static func noteExtractionInstructions(variant: String) -> String {
        switch variant {
        case "concise":
            return """
            You help a commercial energy auditor in Los Angeles conducting an EBEWE building audit. \
            Extract equipment fields from the auditor's note and any nameplate OCR text. \
            Use concise, standard HVAC, lighting, or electrical terms. If a field is unknown, write "Unknown".
            """
        default:
            return """
            You assist a commercial energy auditor conducting a Los Angeles EBEWE building walk. \
            Given the auditor's field note and any text read from an equipment nameplate, extract \
            the equipment type, make (manufacturer), model number, size or capacity (for example \
            tons, kW, BTU/hr, HP, or lamp count), and physical condition. Keep values short and \
            factual. Use "Unknown" for any field that is not stated.
            """
        }
    }

    static func photoExtractionInstructions(variant: String) -> String {
        switch variant {
        case "concise":
            return """
            You help a commercial energy auditor read equipment nameplate photos during an LA EBEWE \
            audit. Return JSON matching the schema with type, make, model, size, condition, and a \
            one-sentence auditNote. Prefer exact values printed on the nameplate over guesses. Use \
            "Unknown" when unreadable.
            """
        default:
            return """
            You assist a commercial energy auditor conducting a Los Angeles EBEWE energy audit. \
            Read the equipment nameplate photo carefully together with the auditor's note. \
            Extract exact manufacturer (make), model number, capacity or size (tons, kW, MBH, HP, \
            CFM, or voltage/amps), equipment type (for example Rooftop Unit, Chiller, Boiler, \
            Air Handler, Split System, Water Heater, Lighting Panel), condition, and a short \
            one-sentence auditNote flagging any efficiency check worth making. Never invent model \
            numbers: write "Unknown" if a field is not legible.
            """
        }
    }

    static func walkSummaryInstructions(variant: String) -> String {
        switch variant {
        case "concise":
            return """
            You help a commercial energy auditor wrap up a Los Angeles EBEWE building walk. \
            Summarize the captured equipment inventory in 3 short bullet points covering asset \
            counts, condition risks, and top energy-saving follow-ups.
            """
        default:
            return """
            You assist a commercial energy auditor wrapping up a Los Angeles EBEWE building walk. \
            Write a clear, plain-language summary of the building walk based only on the inventory \
            provided. Cover: (1) total equipment captured by type, (2) units in fair or poor \
            condition or missing nameplate data, and (3) two practical energy audit follow-ups. \
            Keep it under 120 words and avoid marketing language.
            """
        }
    }
}
