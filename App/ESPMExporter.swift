import Foundation
import UIKit

/// Generates EPA ESPM Property CSV, Single-Meter Copy-Paste TSV grids, ESPM v27.0 XML previews,
/// and the 1-page LADBS 3-Gate Compliance PDF checklist.
enum ESPMExporter {
    static func generatePropertySetupCSV(for building: EBEWEBuilding) -> String {
        let headers = [
            "Property Name",
            "Address 1",
            "City",
            "State",
            "Postal Code",
            "Country",
            "Primary Function",
            "Year Built",
            "Construction Status",
            "ESPM Gross Floor Area (sq ft)",
            "CBC Gross Floor Area (sq ft)",
            "Occupancy (%)",
            "Los Angeles Building ID",
            "Weekly Operating Hours",
            "Workers on Main Shift",
            "Number of Computers",
            "Enclosed Parking (sq ft)",
            "Vacant Gross Floor Area (sq ft)",
        ]

        let row = [
            csvEscape(building.buildingName),
            csvEscape(building.address),
            "Los Angeles",
            "CA",
            csvEscape(building.postalCode),
            "US",
            csvEscape(building.primaryType.displayName),
            String(building.yearBuilt),
            "Existing",
            String(building.espmGrossSqFt),
            String(building.cbcGrossSqFt),
            String(building.occupancyPercent),
            csvEscape(building.normalizedBuildingID),
            String(Int(building.useDetails.weeklyOperatingHours.rounded())),
            String(building.useDetails.workersOnMainShift),
            String(building.useDetails.numberOfComputers),
            String(building.useDetails.completelyEnclosedParkingSqFt),
            String(building.useDetails.vacantGrossSqFt),
        ]

        return headers.joined(separator: ",") + "\n" + row.joined(separator: ",") + "\n"
    }

    static func generateMeterCopyPasteTSVs(for building: EBEWEBuilding) -> [(meterTitle: String, tsv: String)] {
        let activeBills = building.billEntries.filter { !$0.isExcludedSewerOrFire }
        let grouped = Dictionary(grouping: activeBills, by: { "\($0.provider.displayName) - \($0.meterNumber) (\($0.unit))" })

        return grouped.keys.sorted().map { key in
            let sortedRows = (grouped[key] ?? []).sorted { $0.startDate < $1.startDate }
            var lines = ["Start Date\tEnd Date\tUsage\tCost\tEstimation"]
            for bill in sortedRows {
                let usageText = String(format: "%.2f", bill.usage)
                let costText = String(format: "%.2f", bill.costUSD)
                let estText = bill.isEstimated ? "Yes" : "No"
                lines.append("\(bill.startDate)\t\(bill.endDate)\t\(usageText)\t\(costText)\t\(estText)")
            }
            return (meterTitle: key, tsv: lines.joined(separator: "\n"))
        }
    }

    static func generateESPMv27XMLPreview(for building: EBEWEBuilding) -> String {
        let activeBills = building.billEntries.filter { !$0.isExcludedSewerOrFire }
        let meterGroups = Dictionary(grouping: activeBills, by: { $0.meterNumber })

        var meterBlocks: [String] = []
        for meterNumber in meterGroups.keys.sorted() {
            let bills = (meterGroups[meterNumber] ?? []).sorted { $0.startDate < $1.startDate }
            guard let first = bills.first else { continue }
            let espmType: String
            let espmUnit: String
            switch first.provider {
            case .ladwpElectric, .solarPV:
                espmType = "Electric"
                espmUnit = "kWh (thousand Watt-hours)"
            case .socalGas:
                espmType = "Natural Gas"
                espmUnit = "therms"
            case .ladwpWater:
                espmType = "Municipally Supplied Potable Water - Mixed Indoor/Outdoor"
                espmUnit = "ccf (hundred cubic feet)"
            }
            let sampleRows = bills.prefix(2).map { bill in
                """
                    <meterConsumption estimatedValue="\(bill.isEstimated)">
                      <startDate>\(bill.startDate)</startDate>
                      <endDate>\(bill.endDate)</endDate>
                      <usage>\(String(format: "%.2f", bill.usage))</usage>
                      <cost>\(String(format: "%.2f", bill.costUSD))</cost>
                    </meterConsumption>
                """
            }.joined(separator: "\n")

            meterBlocks.append("""
              <meter>
                <type>\(xmlEscape(espmType))</type>
                <name>\(xmlEscape(meterNumber))</name>
                <unitOfMeasure>\(xmlEscape(espmUnit))</unitOfMeasure>
                <propertyRepresentationType>Whole Property</propertyRepresentationType>
                <meterData>
            \(sampleRows)
                </meterData>
              </meter>
            """)
        }

        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!-- EPA ENERGY STAR Portfolio Manager Web Services v27.0 Preview -->
        <property>
          <name>\(xmlEscape(building.buildingName))</name>
          <primaryFunction>\(xmlEscape(building.primaryType.displayName))</primaryFunction>
          <address address1="\(xmlEscape(building.address))" city="Los Angeles" state="CA" postalCode="\(xmlEscape(building.postalCode))" country="US" />
          <grossFloorArea units="Square Feet" temporary="false">
            <value>\(building.espmGrossSqFt)</value>
          </grossFloorArea>
          <yearBuilt>\(building.yearBuilt)</yearBuilt>
          <occupancyPercentage>\(building.occupancyPercent)</occupancyPercentage>
          <additionalIdentifier>
            <additionalIdentifierType id="Los Angeles Building ID" />
            <value>\(xmlEscape(building.normalizedBuildingID))</value>
          </additionalIdentifier>
        \(meterBlocks.joined(separator: "\n"))
        </property>
        """
    }

    static func generateLADBSChecklistPDF(
        for building: EBEWEBuilding,
        issues: [ValidationIssue]
    ) -> Data {
        let pageBounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: pageBounds)
        return renderer.pdfData { ctx in
            ctx.beginPage()

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 16, weight: .bold),
                .foregroundColor: UIColor.black,
            ]
            let sectionAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 12, weight: .bold),
                .foregroundColor: UIColor(red: 0.08, green: 0.34, blue: 0.68, alpha: 1),
            ]
            let bodyAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 10.5, weight: .regular),
                .foregroundColor: UIColor.black,
            ]

            "LA EBEWE PHASE I - 3-GATE COMPLIANCE CHECKLIST".draw(
                in: CGRect(x: 40, y: 36, width: 532, height: 24),
                withAttributes: titleAttrs
            )

            let meta = """
            Building: \(building.buildingName) | Reporting Year: \(building.reportingYear)
            12-Digit LADBS Building ID (NTC Box 2): \(building.normalizedBuildingID) (input: \(building.rawBuildingID))
            Address: \(building.address), Los Angeles, CA \(building.postalCode) (NTC Box 1 ZIP)
            CBC GFA: \(building.cbcGrossSqFt) sq. ft. | ESPM GFA (Excl. Parking): \(building.espmGrossSqFt) sq. ft.
            Shared Corporate Portal Email: \(building.checklist.sharedCorporatePortalEmail.isEmpty ? "(assign shared corporate inbox)" : building.checklist.sharedCorporatePortalEmail)
            """
            meta.draw(in: CGRect(x: 40, y: 68, width: 532, height: 86), withAttributes: bodyAttrs)

            "THREE MANDATORY FILING GATES".draw(
                in: CGRect(x: 40, y: 162, width: 532, height: 18),
                withAttributes: sectionAttrs
            )

            let gates = """
            [\(building.checklist.ladbsRegistrationFeePaid ? "X" : " ")] GATE 1: Pay $64.66 ($61.00 + 6% surcharge) on ladbsservices2.lacity.org/EBEWE by June 1.
                Penalty Cliff: Missed June 1 triggers flat $202.00 invoice, jumping +250% to $707.00 after 30 days + permit holds.
                Receipt #: \(building.checklist.ladbsRegistrationReceiptNumber.isEmpty ? "Pending" : building.checklist.ladbsRegistrationReceiptNumber)

            [\(building.checklist.espmDataQualityCheckerPassed ? "X" : " ")] GATE 2: Complete ESPM setup, associate Whole Property meters, and pass 12/31/\(building.reportingYear) Data Quality Checker.
                LADWP Property Admin ID: \(building.checklist.ladbsPropertyAdminID.isEmpty ? "Pending (reply to usagedata@ladwp.com)" : building.checklist.ladbsPropertyAdminID)

            [\(building.checklist.ladbsDataRequestTransmitted ? "X" : " ")] GATE 3: Click dbs.lacity.gov/benchmarking\(building.reportingYear) in ESPM, transmit Data Request, and confirm LADBS Complied status.
                Submission Date: \(building.checklist.espmSubmissionDateString.isEmpty ? "Pending" : building.checklist.espmSubmissionDateString)
            """
            gates.draw(in: CGRect(x: 40, y: 186, width: 532, height: 170), withAttributes: bodyAttrs)

            "DQC & LADBS VALIDATION SUMMARY (\(issues.count) ITEMS)".draw(
                in: CGRect(x: 40, y: 368, width: 532, height: 18),
                withAttributes: sectionAttrs
            )

            var y: CGFloat = 392
            if issues.isEmpty {
                "All 17 LA EBEWE + ESPM pre-submission checks passed.".draw(
                    in: CGRect(x: 40, y: y, width: 532, height: 18),
                    withAttributes: bodyAttrs
                )
            } else {
                for issue in issues.prefix(12) {
                    let line = "- [\(issue.ruleID) | \(issue.severity.rawValue.uppercased())] \(issue.title)"
                    line.draw(in: CGRect(x: 40, y: y, width: 532, height: 16), withAttributes: bodyAttrs)
                    y += 18
                }
            }

            let retention = """
            LAMC 91.9707 5-YEAR RECORD RETENTION:
            Retain all LADWP/SoCalGas utility invoices, tenant/CISR consent forms (plus \(building.privacyReceipts.count) local Privacy Receipts), \
            LADBS fee receipt, and ESPM confirmation receipt for 5 years.
            """
            retention.draw(in: CGRect(x: 40, y: 690, width: 532, height: 54), withAttributes: bodyAttrs)
        }
    }

    private static func csvEscape(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            return "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return value
    }

    private static func xmlEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
