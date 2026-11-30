import Foundation

/// Pure deterministic LA EBEWE Phase I & EPA ESPM validation engine.
/// Strictly ONLY_ON_DEVICE with zero network dependencies.
enum EBEWERulesEngine {
    struct BuildingIDNormalization: Equatable, Sendable {
        let cleanedInput: String
        let normalizedID: String
        let wasTemporaryID: Bool
        let isValid12Digit: Bool
    }

    struct EligibilityReport: Equatable, Sendable {
        let isCovered: Bool
        let thresholdSqFt: Int
        let satisfiesAB802: Bool
        let standaloneParkingNote: String?
        let lowOccupancyWarning: String?
        let exemptionEmailSubject: String?
        let exemptionEmailBody: String?
    }

    struct AggregationGuidance: Equatable, Sendable {
        let ladwpMeterCount: Int
        let ladwpUsesSelfCertification: Bool
        let ladwpSummary: String
        let socalGasMeterCount: Int
        let socalGasSummary: String
        let solarSummary: String
    }

    // MARK: - ID & Format Validators

    static func normalizeBuildingID(_ raw: String) -> BuildingIDNormalization {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
            .uppercased()

        if cleaned.hasPrefix("T") {
            let digits = String(cleaned.dropFirst())
            if !digits.isEmpty, digits.count <= 9, digits.allSatisfy(\.isNumber) {
                let padded = String(repeating: "0", count: 9 - digits.count) + digits
                return BuildingIDNormalization(
                    cleanedInput: cleaned,
                    normalizedID: "999" + padded,
                    wasTemporaryID: true,
                    isValid12Digit: true
                )
            }
        }

        let isValid = cleaned.count == 12 && cleaned.allSatisfy(\.isNumber)
        return BuildingIDNormalization(
            cleanedInput: cleaned,
            normalizedID: cleaned,
            wasTemporaryID: false,
            isValid12Digit: isValid
        )
    }

    static func isValidFiveDigitZIP(_ zip: String) -> Bool {
        let trimmed = zip.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count == 5 && trimmed.allSatisfy(\.isNumber)
    }

    static func isStrictEightDigitSoCalGasMeter(_ meterName: String) -> Bool {
        let trimmed = meterName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count == 8 && trimmed.allSatisfy(\.isNumber)
    }

    // MARK: - Eligibility & 10 Exemption / Extension Pathways

    static func evaluateEligibility(for building: EBEWEBuilding) -> EligibilityReport {
        let threshold = building.ownership.minimumCBCSqFt
        let isCovered = building.cbcGrossSqFt >= threshold
        let satisfiesAB802 = isCovered && building.cbcGrossSqFt >= 50_000

        let parkingNote: String? = (building.primaryType == .standaloneParking && isCovered)
            ? "Standalone parking garage >= 20,000 sq. ft. CBC GFA must file under its own 12-digit LADBS Building ID."
            : nil

        let lowOccupancyWarning: String? = building.exemption.claimsLowOccupancyOnly
            ? "Not Exempt: Per LADBS Feb 2026 FAQs, < 50% occupancy or 100% vacancy alone does NOT exempt a building under LAMC 91.9705.3."
            : nil

        let normalized = normalizeBuildingID(building.rawBuildingID).normalizedID
        let idLabel = normalized.isEmpty ? "[12-DIGIT-BUILDING-ID]" : normalized

        let subject: String?
        let body: String?

        switch building.exemption.selectedPathway {
        case .none:
            subject = nil
            body = nil
        case .hcaiHealthcare:
            subject = "HCAI Exemption Request - LADBS Building ID: \(idLabel)"
            body = """
            To: ladbs.ebewe@lacity.org
            Subject: HCAI Exemption Request - LADBS Building ID: \(idLabel)

            Building Name: \(building.buildingName)
            LADBS Building ID: \(idLabel)
            Address: \(building.address), Los Angeles, CA \(building.postalCode)
            Reporting Year: \(building.reportingYear)
            Basis: \(ExemptionPathway.hcaiHealthcare.codeBasis)
            Required Attachments: HCAI Facility Name, License #, and BLD-XXXXX identifier.
            Notes: \(building.exemption.supportingNotes)
            """
        case .declaredDisaster:
            subject = "\(building.reportingYear) Disaster Exemption Request - Building ID: \(idLabel)"
            body = """
            To: ladbs.ebewe@lacity.org
            Subject: \(building.reportingYear) Disaster Exemption Request - Building ID: \(idLabel)

            Building Name: \(building.buildingName)
            LADBS Building ID: \(idLabel)
            Address: \(building.address), Los Angeles, CA \(building.postalCode)
            Basis: \(ExemptionPathway.declaredDisaster.codeBasis)
            Required Attachments: LADBS Red/Yellow tag color and inspection records.
            Notes: \(building.exemption.supportingNotes)
            """
        default:
            let pathway = building.exemption.selectedPathway
            let prefix = pathway == .timeExtension ? "Time Extension" : "Exempt"
            subject = "\(prefix) - \(idLabel) - \(building.address)"
            body = """
            To: ladbs.ebewe@lacity.org
            Subject: \(prefix) - \(idLabel) - \(building.address)

            Building Name: \(building.buildingName)
            LADBS Building ID: \(idLabel)
            Address: \(building.address), Los Angeles, CA \(building.postalCode)
            Reporting Year: \(building.reportingYear)
            Pathway: \(pathway.displayName) (\(pathway.codeBasis))
            Required Proof: \(pathway.requiredProof)
            Notes: \(building.exemption.supportingNotes)
            """
        }

        return EligibilityReport(
            isCovered: isCovered,
            thresholdSqFt: threshold,
            satisfiesAB802: satisfiesAB802,
            standaloneParkingNote: parkingNote,
            lowOccupancyWarning: lowOccupancyWarning,
            exemptionEmailSubject: subject,
            exemptionEmailBody: body
        )
    }

    // MARK: - LA Multi-Tenant Aggregation & Solar PV Guidance

    static func evaluateAggregationGuidance(for building: EBEWEBuilding) -> AggregationGuidance {
        var ladwpSerials = Set<String>()
        var gasSerials = Set<String>()

        for scan in building.meterScans {
            let serial = scan.meterSerialNumber.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !serial.isEmpty else { continue }
            switch scan.provider {
            case .ladwpElectric, .ladwpWater:
                ladwpSerials.insert(serial)
            case .socalGas:
                gasSerials.insert(serial)
            case .solarPV:
                break
            }
        }

        for bill in building.billEntries where !bill.isExcludedSewerOrFire {
            let serial = bill.meterNumber.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !serial.isEmpty else { continue }
            switch bill.provider {
            case .ladwpElectric, .ladwpWater:
                ladwpSerials.insert(serial)
            case .socalGas:
                gasSerials.insert(serial)
            case .solarPV:
                break
            }
        }

        let ladwpCount = ladwpSerials.count
        let ladwpSelfCert = ladwpCount >= 3
        let ladwpSummary: String
        if ladwpSelfCert {
            ladwpSummary = "Self-Certification Whole-Building Aggregation (>= 3 meters): Create Electric Aggregate - Whole Building (kWh) and Water Aggregate - Whole Building (Mixed Indoor/Outdoor, ccf). Apply by March 1 (4-6 week lead time), reply directly to usagedata@ladwp.com confirming every physical meter, and never submit duplicate applications."
        } else {
            ladwpSummary = "Sub-Threshold LADWP (< 3 meters): Requires Proof of Ownership (Tax Statement/Grant Deed/Title Report), Owner Consent, and Tenant Consent (or executed lease utility-disclosure clause verified on-device)."
        }

        let gasCount = gasSerials.count
        let socalGasSummary: String
        if !building.hasPhysicalGasMeter {
            socalGasSummary = "All-Electric Building: No physical gas meter present. Do not create a Natural Gas meter in ESPM."
        } else if building.residentialAccountCount == 0 {
            if gasCount >= 3 {
                socalGasSummary = "Commercial SoCalGas Aggregation (>= 3 accounts): Request automatic whole-building therms at eebenchmarking.socalgas.com/ab802/ (no tenant consent; 14-day review / 28-day delivery)."
            } else {
                socalGasSummary = "Commercial SoCalGas Sub-Threshold (1-2 accounts): Requires dual-signed CISR form with 'EPA Benchmarking' checked. Name individual ESPM gas meters using only the exact 8-digit meter number (e.g., 48291037)."
            }
        } else {
            if gasCount >= 5 {
                socalGasSummary = "Residential/Mixed-Use SoCalGas Aggregation (>= 5 accounts): Request automatic whole-building therms at eebenchmarking.socalgas.com/ab802/."
            } else {
                socalGasSummary = "Residential/Mixed-Use SoCalGas Sub-Threshold (1-4 accounts): Requires signed CISR forms with 'EPA Benchmarking' checked and strict 8-digit meter naming in ESPM."
            }
        }

        let solarSummary: String
        switch building.solarMode {
        case .none:
            solarSummary = "No on-site Solar PV configured."
        case .standardDualMeter:
            solarSummary = "Standard Dual-Meter: Log total grid import G on Electric - Grid and onsite Ru + exported Rex on Electric - Solar. Never log gross R alongside net N."
        case .utilityNetMeterThreeMeter:
            solarSummary = "EPA Part 4 (3 Meters): Grid Meter 1 (net N) + Grid Meter 2 (exported Rex) = G, plus Solar Meter 3 (Ru + Rex)."
        case .fallbackWithoutExport:
            solarSummary = "EPA Part 3a/3b Fallback: Without export data, log both net N and gross R as Electric - Grid meters for exact site energy."
        }

        return AggregationGuidance(
            ladwpMeterCount: ladwpCount,
            ladwpUsesSelfCertification: ladwpSelfCert,
            ladwpSummary: ladwpSummary,
            socalGasMeterCount: gasCount,
            socalGasSummary: socalGasSummary,
            solarSummary: solarSummary
        )
    }

    // MARK: - 17-Rule LA EBEWE + ESPM Pre-Submission Validator

    static func validateBuilding(_ building: EBEWEBuilding) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []

        // LA-ID-01: 12-digit LADBS Building ID
        let idNorm = normalizeBuildingID(building.rawBuildingID)
        if !idNorm.isValid12Digit {
            issues.append(ValidationIssue(
                ruleID: "LA-ID-01",
                layer: "LADBS",
                severity: .blocker,
                title: "Invalid 12-Digit LADBS Building ID",
                detail: "Building ID '\(building.rawBuildingID)' does not normalize to 12 numeric digits.",
                remediation: "Enter the exact 12-digit LADBS Building ID from Notice to Comply Box 2 (legacy T-prefixed IDs normalize automatically to 999...)."
            ))
        }

        // LA-ID-02: 5-digit ZIP matching NTC Box 1
        if !isValidFiveDigitZIP(building.postalCode) {
            issues.append(ValidationIssue(
                ruleID: "LA-ID-02",
                layer: "LADBS",
                severity: .blocker,
                title: "Invalid 5-Digit ZIP Code",
                detail: "Postal code '\(building.postalCode)' must be 5 numeric digits matching Notice to Comply Box 1.",
                remediation: "Enter the 5-digit LA ZIP code printed in Box 1 of the LADBS Notice to Comply."
            ))
        }

        // LA-FEE-01: Annual $64.66 LADBS registration fee paid
        if !building.checklist.ladbsRegistrationFeePaid {
            issues.append(ValidationIssue(
                ruleID: "LA-FEE-01",
                layer: "LADBS",
                severity: .blocker,
                title: "LADBS Registration Fee ($64.66) Unpaid",
                detail: "ESPM transmission alone leaves the building NOT COMPLIED until the $64.66 LADBS annual fee ($61 + 6% surcharge) is paid.",
                remediation: "Pay $64.66 on ladbsservices2.lacity.org/EBEWE before June 1 (unpaid $202 fine jumps 250% to $707 after 30 days) and log the receipt number."
            ))
        }

        let activeBills = building.billEntries.filter { !$0.isExcludedSewerOrFire }

        // LA-WTR-01: Mandatory Whole-Property Potable Water covering full reporting year
        let waterBills = activeBills.filter { $0.provider == .ladwpWater }
        let hasWaterCoverage = building.enrolledLADWPWholeBuildingWaterSync
            || coversFullCalendarYear(bills: waterBills, year: building.reportingYear)
        if !hasWaterCoverage {
            issues.append(ValidationIssue(
                ruleID: "LA-WTR-01",
                layer: "LADBS",
                severity: .blocker,
                title: "Missing Mandatory Whole-Building Water Coverage",
                detail: "LA EBEWE requires 12 full months of Municipally Supplied Potable Water (Mixed Indoor/Outdoor, ccf/HCF) covering \(building.reportingYear)-01-01 through \(building.reportingYear)-12-31.",
                remediation: "Import all LADWP compound water meter bills (SMALL + LARGE dials summed in HCF = ccf) or confirm active LADWP Whole-Building Water Sync."
            ))
        }

        // LA-GAS-08: Strict 8-digit SoCalGas individual meter naming
        if building.hasPhysicalGasMeter {
            var badGasNames = Set<String>()
            for scan in building.meterScans where scan.provider == .socalGas {
                if !isStrictEightDigitSoCalGasMeter(scan.meterSerialNumber) {
                    badGasNames.insert(scan.meterSerialNumber)
                }
            }
            for bill in activeBills where bill.provider == .socalGas {
                if !isStrictEightDigitSoCalGasMeter(bill.meterNumber) {
                    badGasNames.insert(bill.meterNumber)
                }
            }
            if !badGasNames.isEmpty {
                let joined = badGasNames.sorted().joined(separator: ", ")
                issues.append(ValidationIssue(
                    ruleID: "LA-GAS-08",
                    layer: "LADBS",
                    severity: .blocker,
                    title: "SoCalGas Meter Name Must Be Exact 8 Digits",
                    detail: "Found non-8-digit SoCalGas meter identifier(s): \(joined).",
                    remediation: "Rename disaggregated SoCalGas meters in ESPM to the exact 8-digit numeric meter number with zero prefixes or spaces."
                ))
            }
        }

        // PM-SOL-01: Solar R + N double-counting fallacy
        if building.solarMode != .none && building.mistakenlyLoggedGrossSolarWithNetGrid {
            issues.append(ValidationIssue(
                ruleID: "PM-SOL-01",
                layer: "ESPM",
                severity: .blocker,
                title: "Solar PV R + N Double-Counting Detected",
                detail: "Logging gross solar generation (R) alongside net grid consumption (N) double-counts exported solar and distorts Source EUI.",
                remediation: "Log gross grid import (G) with onsite solar (Ru) + export (Rex), or use EPA Part 3a/3b Grid fallback."
            ))
        }

        // Group active bills by meterNumber for PM-COV-01, PM-GAP-01, PM-DUR-01
        let billsByMeter = Dictionary(grouping: activeBills, by: { $0.meterNumber })
        for (meterNumber, meterBills) in billsByMeter.sorted(by: { $0.key < $1.key }) {
            let dated = meterBills.compactMap { bill -> (UtilityBillEntry, Date, Date)? in
                guard let s = parseISODate(bill.startDate), let e = parseISODate(bill.endDate) else {
                    return nil
                }
                return (bill, s, e)
            }.sorted { $0.1 < $1.1 }

            guard !dated.isEmpty else { continue }

            // PM-COV-01: Full calendar year Jan 1 - Dec 31
            if !coversFullCalendarYear(dated: dated, year: building.reportingYear) {
                issues.append(ValidationIssue(
                    ruleID: "PM-COV-01",
                    layer: "ESPM",
                    severity: .blocker,
                    title: "Meter \(meterNumber) Covers Less Than Full Calendar Year",
                    detail: "Meter \(meterNumber) does not span \(building.reportingYear)-01-01 through \(building.reportingYear)-12-31.",
                    remediation: "Import missing boundary bills (typically 13 billing periods) so MIN(startDate) <= \(building.reportingYear)-01-01 and MAX(endDate) >= \(building.reportingYear)-12-31."
                ))
            }

            // PM-GAP-01: Pairwise gap/overlap check (0 or 1 day diff is valid for LADWP shared read dates)
            if dated.count >= 2 {
                for idx in 0..<(dated.count - 1) {
                    let prev = dated[idx]
                    let next = dated[idx + 1]
                    let diff = daysBetween(prev.2, next.1)
                    if diff > 1 {
                        issues.append(ValidationIssue(
                            ruleID: "PM-GAP-01",
                            layer: "ESPM",
                            severity: .blocker,
                            title: "Billing Gap on Meter \(meterNumber) (\(diff) Days)",
                            detail: "Gap between \(prev.0.endDate) and \(next.0.startDate) on meter \(meterNumber) triggers ESPM 'Meter has gaps'.",
                            remediation: "Add the missing billing period covering \(prev.0.endDate) to \(next.0.startDate) before running ESPM DQC."
                        ))
                    } else if diff < 0 {
                        issues.append(ValidationIssue(
                            ruleID: "PM-GAP-01",
                            layer: "ESPM",
                            severity: .blocker,
                            title: "Billing Overlap on Meter \(meterNumber) (\(-diff) Days)",
                            detail: "Overlap between \(prev.0.endDate) and \(next.0.startDate) on meter \(meterNumber) triggers ESPM 'Meter has overlaps'.",
                            remediation: "Correct the overlapping billing period dates so consecutive rows share the exact read date (0 days) or start the next day (+1 day)."
                        ))
                    }
                }
            }

            // PM-DUR-01: Energy bill span > 65 days warning
            for (bill, start, end) in dated where bill.provider != .ladwpWater {
                let span = daysBetween(start, end)
                if span > 65 {
                    issues.append(ValidationIssue(
                        ruleID: "PM-DUR-01",
                        layer: "ESPM",
                        severity: .warning,
                        title: "Long Energy Billing Period on \(meterNumber) (\(span) Days)",
                        detail: "Billing period \(bill.startDate) to \(bill.endDate) exceeds 65 days and can suppress Weather Normalized EUI.",
                        remediation: "Verify whether the utility issued a multi-month catch-up bill and split if monthly reads are available."
                    ))
                }
            }
        }

        // PM-ASC-01: Whole-Property meter association
        if !building.checklist.espmWholeBuildingMetersAssociated {
            issues.append(ValidationIssue(
                ruleID: "PM-ASC-01",
                layer: "ESPM",
                severity: .blocker,
                title: "Meters Not Associated as Whole Property",
                detail: "Unassociated meters are excluded from ESPM metrics and report 0 usage.",
                remediation: "Confirm Whole Property meter association in ESPM (or via POST /association/property/{id}/meter) and check off the checklist item."
            ))
        }

        // PM-GFA-01: ESPM Property GFA must be positive and exclude parking
        let maxNonParkingSqFt = building.useDetails.completelyEnclosedParkingSqFt > 0
            ? max(0, building.cbcGrossSqFt - building.useDetails.completelyEnclosedParkingSqFt)
            : building.cbcGrossSqFt
        if building.espmGrossSqFt <= 0 || (building.useDetails.totalParkingSqFt > 0 && building.espmGrossSqFt > maxNonParkingSqFt) {
            issues.append(ValidationIssue(
                ruleID: "PM-GFA-01",
                layer: "ESPM",
                severity: .blocker,
                title: "Invalid ESPM Gross Floor Area",
                detail: "ESPM Property GFA (\(building.espmGrossSqFt) sq. ft.) must be > 0 and exclude parking (CBC GFA: \(building.cbcGrossSqFt) sq. ft.).",
                remediation: "Set ESPM GFA to conditioned/non-parking floor area only; report parking separately in Property Use Details."
            ))
        }

        // PM-PRK-01: Total Parking Area <= ESPM Property GFA (score blocker)
        if building.primaryType != .standaloneParking && building.useDetails.totalParkingSqFt > building.espmGrossSqFt {
            issues.append(ValidationIssue(
                ruleID: "PM-PRK-01",
                layer: "ESPM",
                severity: .scoreBlocker,
                title: "Parking Area Exceeds ESPM Property GFA",
                detail: "Parking (\(building.useDetails.totalParkingSqFt) sq. ft.) exceeds ESPM GFA (\(building.espmGrossSqFt) sq. ft.), suppressing the 1-100 ENERGY STAR score.",
                remediation: "Verify whether the garage should be reported as a standalone parking building or reduce auxiliary parking area to <= ESPM GFA."
            ))
        }

        // PM-USE-01: Required Property Use Details confirmed
        if !building.useDetails.confirmedByUser {
            issues.append(ValidationIssue(
                ruleID: "PM-USE-01",
                layer: "ESPM",
                severity: .scoreBlocker,
                title: "Property Use Details Not Confirmed",
                detail: "Weekly operating hours, workstations/units, and HVAC coverage must be confirmed to avoid default-value score suppression.",
                remediation: "Review and confirm Property Use Details in Step 2 after completing the lobby and floor walkthrough."
            ))
        }

        // PM-VAC-01: Vacant space > 10% of ESPM GFA
        if building.espmGrossSqFt > 0 {
            let vacantRatio = Double(building.useDetails.vacantGrossSqFt) / Double(building.espmGrossSqFt)
            if vacantRatio > 0.10 {
                let pct = Int((vacantRatio * 100).rounded())
                issues.append(ValidationIssue(
                    ruleID: "PM-VAC-01",
                    layer: "ESPM/LADBS",
                    severity: .warning,
                    title: "Vacant Space Exceeds 10% of GFA (\(pct)%)",
                    detail: "Vacant area (\(building.useDetails.vacantGrossSqFt) sq. ft.) exceeds 10% of ESPM GFA.",
                    remediation: "Create a separate Vacant Property Use in ESPM per EPA/LADBS rules (remember vacancy does not exempt the building)."
                ))
            }
        }

        // PM-OUT-01: Plausible EUI/WUI outlier check (catches 40x CT multiplier or 748x HCF-to-gallon bugs)
        if building.espmGrossSqFt > 0 {
            let totalKWh = activeBills
                .filter { $0.provider == .ladwpElectric }
                .reduce(0.0) { $0 + $1.usage }
            if totalKWh > 0 {
                let kBtuPerSqFt = (totalKWh * 3.412) / Double(building.espmGrossSqFt)
                if kBtuPerSqFt < 2.0 || kBtuPerSqFt > 600.0 {
                    issues.append(ValidationIssue(
                        ruleID: "PM-OUT-01",
                        layer: "ESPM",
                        severity: .warning,
                        title: "Implausible Electric EUI Outlier (\(String(format: "%.1f", kBtuPerSqFt)) kBtu/ft2)",
                        detail: "Electric intensity is outside normal commercial bounds (2-600 kBtu/ft2), often caused by a missed 40x CT multiplier.",
                        remediation: "Check the MULTIPLIER column on LADWP commercial electric SA blocks."
                    ))
                }
            }

            let totalHCF = waterBills.reduce(0.0) { $0 + $1.usage }
            if totalHCF > 0 {
                let galPerSqFt = (totalHCF * 748.0) / Double(building.espmGrossSqFt)
                if galPerSqFt > 500.0 {
                    issues.append(ValidationIssue(
                        ruleID: "PM-OUT-01",
                        layer: "ESPM",
                        severity: .warning,
                        title: "Implausible Water Intensity Outlier (\(String(format: "%.0f", galPerSqFt)) gal/ft2)",
                        detail: "Water intensity looks ~748x too high or unusually extreme.",
                        remediation: "Confirm 1 HCF == 1 ccf in ESPM and ensure raw gallons were not entered as ccf."
                    ))
                }
            }
        }

        return issues
    }

    // MARK: - UTC Gregorian Date Helpers

    private static var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return cal
    }

    static func parseISODate(_ value: String) -> Date? {
        let parts = value.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2])
        else { return nil }
        var comps = DateComponents()
        comps.calendar = utcCalendar
        comps.timeZone = TimeZone(secondsFromGMT: 0)
        comps.year = year
        comps.month = month
        comps.day = day
        return utcCalendar.date(from: comps)
    }

    static func daysBetween(_ start: Date, _ end: Date) -> Int {
        utcCalendar.dateComponents([.day], from: start, to: end).day ?? 0
    }

    private static func coversFullCalendarYear(bills: [UtilityBillEntry], year: Int) -> Bool {
        let dated = bills.compactMap { bill -> (UtilityBillEntry, Date, Date)? in
            guard let s = parseISODate(bill.startDate), let e = parseISODate(bill.endDate) else {
                return nil
            }
            return (bill, s, e)
        }
        return coversFullCalendarYear(dated: dated, year: year)
    }

    private static func coversFullCalendarYear(
        dated: [(UtilityBillEntry, Date, Date)],
        year: Int
    ) -> Bool {
        guard let minStart = dated.map(\.1).min(),
              let maxEnd = dated.map(\.2).max(),
              let jan1 = parseISODate("\(year)-01-01"),
              let dec31 = parseISODate("\(year)-12-31")
        else { return false }
        return minStart <= jan1 && maxEnd >= dec31
    }
}
