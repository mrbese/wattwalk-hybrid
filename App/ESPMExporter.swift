import Foundation
import UIKit

/// Generates EPA ESPM Property CSV, Single-Meter Copy-Paste TSV grids, complete ESPM v27.0 XML,
/// DOE BuildingSync v2.x XML, and a structured 3-Page LA EBEWE Phase I + ASHRAE Level II Compliance Dossier PDF.
enum ESPMExporter {
    static func generatePropertySetupCSV(for building: EBEWEBuilding) -> String {
        let spatial = RoomPlanSpatialService.summarize(building: building)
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
            "Percent That Can Be Heated",
            "Percent That Can Be Cooled",
            "Window-to-Wall Ratio (%)",
            "Los Angeles Building ID",
            "Weekly Operating Hours",
            "Workers on Main Shift",
            "Number of Computers",
            "Commercial Refrigeration Units",
            "Walk-In Coolers",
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
            String(spatial.percentHeated),
            String(spatial.percentCooled),
            String(spatial.weightedWWRPercent),
            csvEscape(building.normalizedBuildingID),
            String(Int(building.useDetails.weeklyOperatingHours.rounded())),
            String(building.useDetails.workersOnMainShift),
            String(building.useDetails.numberOfComputers),
            String(building.useDetails.commercialRefrigerationUnits),
            String(building.useDetails.walkInCoolerCount),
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

    /// Exports COMPLETE EPA ENERGY STAR Portfolio Manager Web Services v27.0 XML including all active billing rows.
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
            let allRows = bills.map { bill in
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
            \(allRows)
                </meterData>
              </meter>
            """)
        }

        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!-- EPA ENERGY STAR Portfolio Manager Web Services v27.0 Complete Export -->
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

    /// Exports DOE BuildingSync v2.x XML aligned with ASHRAE Standard 211 (FloorAreas, Sections, Equipment, Measures).
    static func generateBuildingSyncXML(for building: EBEWEBuilding) -> String {
        let spatial = RoomPlanSpatialService.summarize(building: building)
        let baseline = ASHRAE211Engine.computeBaseline(for: building)
        let measures = building.ashraeMeasures.isEmpty
            ? ASHRAE211Engine.generateDeterministicMeasures(for: building, baseline: baseline)
            : building.ashraeMeasures

        let sectionBlocks = building.spatialZones.enumerated().map { idx, z in
            """
                <auc:Section ID="Section-\(idx + 1)">
                  <auc:SectionType>\(xmlEscape(z.spaceUseLabel))</auc:SectionType>
                  <auc:FloorAreas>
                    <auc:FloorArea>
                      <auc:FloorAreaType>\(z.conditioning.isParkingCarveOut ? "Unconditioned" : (z.conditioning.isCooled ? "Conditioned" : "Unconditioned"))</auc:FloorAreaType>
                      <auc:FloorAreaValue>\(z.areaSqFt)</auc:FloorAreaValue>
                    </auc:FloorArea>
                  </auc:FloorAreas>
                  <auc:WindowToWallRatio>\(String(format: "%.2f", Double(z.windowToWallRatioPercent) / 100.0))</auc:WindowToWallRatio>
                  <auc:UserDefinedFields>
                    <auc:UserDefinedField>
                      <auc:FieldName>SpatialMeasurementSource</auc:FieldName>
                      <auc:FieldValue>\(xmlEscape(z.measurementSource.badgeLabel))</auc:FieldValue>
                    </auc:UserDefinedField>
                  </auc:UserDefinedFields>
                </auc:Section>
            """
        }.joined(separator: "\n")

        let measureBlocks = measures.enumerated().map { idx, m in
            """
                <auc:Measure ID="Measure-\(idx + 1)">
                  <auc:SystemCategoryAffected>\(xmlEscape(m.track.displayName))</auc:SystemCategoryAffected>
                  <auc:TechnologyCategories>
                    <auc:TechnologyCategory>\(xmlEscape(m.title))</auc:TechnologyCategory>
                  </auc:TechnologyCategories>
                  <auc:LongDescription>\(xmlEscape(m.proposedAction))</auc:LongDescription>
                  <auc:MeasureCost>\(String(format: "%.0f", m.estimatedCapexUSD))</auc:MeasureCost>
                  <auc:AnnualCostSavings>\(String(format: "%.0f", m.annualCostSavingsUSD))</auc:AnnualCostSavings>
                  <auc:SimplePayback>\(String(format: "%.2f", m.simplePaybackYears))</auc:SimplePayback>
                </auc:Measure>
            """
        }.joined(separator: "\n")

        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!-- DOE BuildingSync v2.5 / ASHRAE Standard 211 Level II Export -->
        <auc:BuildingSync xmlns:auc="http://buildingsync.net/schemas/bedes-auc/2019" version="2.5.0">
          <auc:Facilities>
            <auc:Facility ID="Facility-1">
              <auc:Sites>
                <auc:Site ID="Site-1">
                  <auc:Buildings>
                    <auc:Building ID="Building-\(xmlEscape(building.normalizedBuildingID))">
                      <auc:PremisesName>\(xmlEscape(building.buildingName))</auc:PremisesName>
                      <auc:Address>
                        <auc:StreetAddressDetail>
                          <auc:Simplified>
                            <auc:StreetAddress>\(xmlEscape(building.address))</auc:StreetAddress>
                          </auc:Simplified>
                        </auc:StreetAddressDetail>
                        <auc:City>Los Angeles</auc:City>
                        <auc:State>CA</auc:State>
                        <auc:PostalCode>\(xmlEscape(building.postalCode))</auc:PostalCode>
                      </auc:Address>
                      <auc:BuildingClassification>Commercial</auc:BuildingClassification>
                      <auc:OccupancyClassification>\(xmlEscape(building.primaryType.displayName))</auc:OccupancyClassification>
                      <auc:FloorAreas>
                        <auc:FloorArea>
                          <auc:FloorAreaType>Gross</auc:FloorAreaType>
                          <auc:FloorAreaValue>\(building.cbcGrossSqFt)</auc:FloorAreaValue>
                        </auc:FloorArea>
                        <auc:FloorArea>
                          <auc:FloorAreaType>Conditioned</auc:FloorAreaType>
                          <auc:FloorAreaValue>\(spatial.heatedAndCooledSqFt)</auc:FloorAreaValue>
                        </auc:FloorArea>
                        <auc:FloorArea>
                          <auc:FloorAreaType>Unconditioned</auc:FloorAreaType>
                          <auc:FloorAreaValue>\(spatial.unconditionedSqFt + spatial.enclosedParkingSqFt)</auc:FloorAreaValue>
                        </auc:FloorArea>
                      </auc:FloorAreas>
                      <auc:YearOfConstruction>\(building.yearBuilt)</auc:YearOfConstruction>
                      <auc:Sections>
        \(sectionBlocks)
                      </auc:Sections>
                    </auc:Building>
                  </auc:Buildings>
                </auc:Site>
              </auc:Sites>
              <auc:Measures>
        \(measureBlocks)
              </auc:Measures>
              <auc:Reports>
                <auc:Report ID="Report-ASHRAE211">
                  <auc:ASHRAEAuditLevel>Level 2: Energy Survey and Analysis</auc:ASHRAEAuditLevel>
                  <auc:SiteEUI>\(String(format: "%.1f", baseline.siteEUI))</auc:SiteEUI>
                  <auc:SourceEUI>\(String(format: "%.1f", baseline.sourceEUI))</auc:SourceEUI>
                </auc:Report>
              </auc:Reports>
            </auc:Facility>
          </auc:Facilities>
        </auc:BuildingSync>
        """
    }

    /// Generates an Auditor-Grade 3-Page LA EBEWE Phase I + ASHRAE Standard 211 Level II Compliance Dossier PDF.
    static func generateLADBSChecklistPDF(
        for building: EBEWEBuilding,
        issues: [ValidationIssue]
    ) -> Data {
        let pageBounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: pageBounds)
        let spatial = RoomPlanSpatialService.summarize(building: building)
        let baseline = ASHRAE211Engine.computeBaseline(for: building)
        let measures = building.ashraeMeasures.isEmpty
            ? ASHRAE211Engine.generateDeterministicMeasures(for: building, baseline: baseline)
            : building.ashraeMeasures
        let dueInfo = PhaseIIDueDateLookup.lookup(normalizedBuildingID: building.normalizedBuildingID)

        let basalt = UIColor(red: 0.08, green: 0.08, blue: 0.08, alpha: 1)
        let copper = UIColor(red: 0.64, green: 0.36, blue: 0.14, alpha: 1)
        let patina = UIColor(red: 0.14, green: 0.45, blue: 0.34, alpha: 1)
        let subtleBg = UIColor(red: 0.96, green: 0.95, blue: 0.93, alpha: 1)
        let inkMuted = UIColor(red: 0.35, green: 0.34, blue: 0.32, alpha: 1)

        let h1Attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 16, weight: .bold), .foregroundColor: UIColor.white]
        let h1SubAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.monospacedSystemFont(ofSize: 9.5, weight: .medium), .foregroundColor: UIColor(white: 0.84, alpha: 1)]
        let secAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11.5, weight: .bold), .foregroundColor: copper]
        let bodyAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 9.8, weight: .regular), .foregroundColor: basalt]
        let boldAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 9.8, weight: .bold), .foregroundColor: basalt]
        let monoAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.monospacedSystemFont(ofSize: 8.8, weight: .regular), .foregroundColor: basalt]
        let mutedAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 8.5, weight: .regular), .foregroundColor: inkMuted]

        func drawHeader(ctx: UIGraphicsPDFRendererContext, pageNum: Int, subtitle: String) {
            basalt.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 612, height: 74))
            copper.setFill()
            ctx.fill(CGRect(x: 0, y: 74, width: 612, height: 3))
            "WATTWALK  |  LA EBEWE & ASHRAE LEVEL II COMPLIANCE DOSSIER".draw(
                in: CGRect(x: 36, y: 18, width: 540, height: 22),
                withAttributes: h1Attrs
            )
            "\(building.buildingName.uppercased())  ·  LADBS ID \(building.normalizedBuildingID)  ·  \(subtitle)  ·  PAGE \(pageNum) OF 3".draw(
                in: CGRect(x: 36, y: 44, width: 540, height: 18),
                withAttributes: h1SubAttrs
            )
        }

        func drawFooter(pageNum: Int) {
            let text = "Generated by Wattwalk Hybrid AI (Apple Foundation Models on-device + Firebase AI Logic gemini-4-neon)  ·  0B Raw Tenant PII Sent to Cloud  ·  Page \(pageNum)/3"
            text.draw(in: CGRect(x: 36, y: 760, width: 540, height: 16), withAttributes: mutedAttrs)
        }

        return renderer.pdfData { ctx in
            // ===================== PAGE 1: EXECUTIVE SUMMARY & SPATIAL RECONCILIATION =====================
            ctx.beginPage()
            drawHeader(ctx: ctx, pageNum: 1, subtitle: "EXECUTIVE SUMMARY & SPATIAL AUDIT")

            // Property Identity & Compliance Cycle Card
            subtleBg.setFill()
            ctx.fill(CGRect(x: 36, y: 92, width: 540, height: 96))
            "1. PROPERTY PROFILE & LA EBEWE DEADLINES".draw(in: CGRect(x: 48, y: 100, width: 516, height: 16), withAttributes: secAttrs)
            let phase2Line = dueInfo.map { "Phase II A/RCx (5-Yr Cycle): Due \($0.dueDateLabel) ($193.98 LADBS Fee, LAMC Table 91.9708.2)" } ?? "Phase II A/RCx: Check Building ID"
            let profile = """
            Property: \(building.buildingName)   |   Primary Use: \(building.primaryType.displayName)   |   Year Built: \(building.yearBuilt)   |   Occupancy: \(building.occupancyPercent)%
            Address: \(building.address), Los Angeles, CA \(building.postalCode)   |   12-Digit LADBS ID: \(building.normalizedBuildingID) (input: \(building.rawBuildingID))
            Phase I Benchmarking (Annual): Reporting Year \(building.reportingYear), Due June 1 ($64.66 LADBS Fee)
            \(phase2Line)
            """
            profile.draw(in: CGRect(x: 48, y: 118, width: 516, height: 64), withAttributes: bodyAttrs)

            // KPI Scorecard Row
            "2. ASHRAE STANDARD 211 ENERGY, WATER & CARBON SCORECARD".draw(in: CGRect(x: 36, y: 204, width: 540, height: 16), withAttributes: secAttrs)
            let kpis: [(String, String)] = [
                ("SITE EUI", String(format: "%.1f kBtu/ft²", baseline.siteEUI)),
                ("SOURCE EUI", String(format: "%.1f kBtu/ft²", baseline.sourceEUI)),
                ("ENERGY COST (ECI)", String(format: "$%.2f /ft²", baseline.energyCostIndexUSDPerSqFt)),
                ("WATER (WUI)", String(format: "%.1f gal/ft²", baseline.waterUseIntensityGalPerSqFt)),
                ("CARBON (GHGI)", String(format: "%.0f MTCO2e", baseline.annualMTCO2e)),
                ("LIGHTING (LPD)", String(format: "%.2f W/ft²", baseline.lightingPowerDensityWPerSqFt)),
            ]
            for (idx, kpi) in kpis.enumerated() {
                let col = idx % 3
                let row = idx / 3
                let rect = CGRect(x: 36 + CGFloat(col) * 184, y: 226 + CGFloat(row) * 48, width: 172, height: 40)
                subtleBg.setFill()
                ctx.fill(rect)
                kpi.0.draw(in: CGRect(x: rect.minX + 10, y: rect.minY + 6, width: 152, height: 12), withAttributes: mutedAttrs)
                kpi.1.draw(in: CGRect(x: rect.minX + 10, y: rect.minY + 20, width: 152, height: 16), withAttributes: boldAttrs)
            }

            // Spatial & Conditioned Area Table
            "3. CONDITIONED AREA, PARKING CARVE-OUT & WALKTHROUGH PROPERTY USE COUNTS".draw(in: CGRect(x: 36, y: 334, width: 540, height: 16), withAttributes: secAttrs)
            let areaSummary = """
            CBC Gross Floor Area (Incl. Parking): \(building.cbcGrossSqFt.formatted()) ft²   |   ESPM Building GFA (Excl. Parking): \(building.espmGrossSqFt.formatted()) ft²
            Conditioned: \(spatial.heatedAndCooledSqFt.formatted()) ft² (\(spatial.percentHeated)% Heated / \(spatial.percentCooled)% Cooled)   |   Unconditioned: \(spatial.unconditionedSqFt.formatted()) ft²   |   Parking Carved Out: \(spatial.enclosedParkingSqFt.formatted()) ft²   |   WWR: \(spatial.weightedWWRPercent)%
            Walkthrough Use Counts: \(Int(building.useDetails.weeklyOperatingHours)) hrs/wk  ·  \(building.useDetails.workersOnMainShift) main-shift workers  ·  \(building.useDetails.numberOfComputers) computers  ·  \(building.useDetails.commercialRefrigerationUnits) comm. fridges  ·  \(building.useDetails.walkInCoolerCount) walk-in coolers  ·  \(building.useDetails.vacantGrossSqFt.formatted()) ft² vacant
            """
            areaSummary.draw(in: CGRect(x: 36, y: 356, width: 540, height: 54), withAttributes: bodyAttrs)

            var y: CGFloat = 416
            "ZONE NAME                         CONDITIONING                 AREA (FT²)   WWR    SOURCE".draw(in: CGRect(x: 36, y: y, width: 540, height: 14), withAttributes: monoAttrs)
            y += 15
            for z in building.spatialZones.prefix(6) {
                let line = String(format: "%-33@ %-28@ %9@  %3d%%   %@",
                                  String(z.zoneName.prefix(32)),
                                  String(z.conditioning.displayName.prefix(27)),
                                  z.areaSqFt.formatted(),
                                  z.windowToWallRatioPercent,
                                  z.measurementSource.badgeLabel)
                line.draw(in: CGRect(x: 36, y: y, width: 540, height: 14), withAttributes: monoAttrs)
                y += 15
            }

            // Walkthrough Video Cross-Check Findings
            y = max(y + 16, 520)
            "4. MULTIMODAL WALKTHROUGH CROSS-CHECK (GEMINI-4-NEON)".draw(in: CGRect(x: 36, y: y, width: 540, height: 16), withAttributes: secAttrs)
            y += 20
            if let audit = building.crossCheckAudit {
                audit.overallSummary.draw(in: CGRect(x: 36, y: y, width: 540, height: 42), withAttributes: bodyAttrs)
                y += 46
                for f in audit.findings.prefix(6) {
                    let ts = f.videoTimestamp.map { "[\($0)] " } ?? ""
                    let line = "- \(ts)[\(f.category.rawValue.uppercased())] \(f.title): \(f.detail)"
                    line.draw(in: CGRect(x: 36, y: y, width: 540, height: 26), withAttributes: mutedAttrs)
                    y += 26
                }
            } else {
                "Walkthrough video cross-check pending online cloud pass.".draw(in: CGRect(x: 36, y: y, width: 540, height: 16), withAttributes: mutedAttrs)
            }
            drawFooter(pageNum: 1)

            // ===================== PAGE 2: METER LEDGER, ASHRAE 211 END-USE & EQUIPMENT INVENTORY =====================
            ctx.beginPage()
            drawHeader(ctx: ctx, pageNum: 2, subtitle: "UTILITY LEDGER, END-USE BALANCE & EQUIPMENT")

            "5. WHOLE-BUILDING METER & ANNUAL CONSUMPTION LEDGER".draw(in: CGRect(x: 36, y: 92, width: 540, height: 16), withAttributes: secAttrs)
            let activeBills = building.billEntries.filter { !$0.isExcludedSewerOrFire }
            let grouped = Dictionary(grouping: activeBills, by: { "\($0.provider.displayName)|\($0.meterNumber)|\($0.unit)" })
            var y2: CGFloat = 114
            "PROVIDER           METER NUMBER          CT    PERIODS    ANNUAL USAGE          ANNUAL COST".draw(in: CGRect(x: 36, y: y2, width: 540, height: 14), withAttributes: monoAttrs)
            y2 += 16
            if grouped.isEmpty {
                "No parsed utility bill periods attached yet. Import LADWP/SoCalGas PDFs in Step 3.".draw(in: CGRect(x: 36, y: y2, width: 540, height: 16), withAttributes: mutedAttrs)
                y2 += 20
            } else {
                for key in grouped.keys.sorted() {
                    let rows = grouped[key] ?? []
                    let parts = key.split(separator: "|")
                    let prov = parts.count > 0 ? String(parts[0]) : ""
                    let mtr = parts.count > 1 ? String(parts[1]) : ""
                    let unit = parts.count > 2 ? String(parts[2]) : ""
                    let totalUsage = rows.reduce(0.0) { $0 + $1.usage }
                    let totalCost = rows.reduce(0.0) { $0 + $1.costUSD }
                    let mult = rows.map(\.multiplier).max() ?? 1
                    let line = String(format: "%-18@ %-21@ %3.0fx  %4d rows  %12@ %-7@  $%@",
                                      String(prov.prefix(17)),
                                      String(mtr.prefix(20)),
                                      mult,
                                      rows.count,
                                      Int(totalUsage.rounded()).formatted(),
                                      unit,
                                      Int(totalCost.rounded()).formatted())
                    line.draw(in: CGRect(x: 36, y: y2, width: 540, height: 15), withAttributes: monoAttrs)
                    y2 += 16
                }
            }
            let excludedNote = String(format: "Excluded Non-Benchmark Municipal Charges (LASAN Sewer & Standby Fire): $%@ (Excluded per EPA/LADBS rules)", Int(baseline.excludedSewerFireCostUSD.rounded()).formatted())
            excludedNote.draw(in: CGRect(x: 36, y: y2 + 4, width: 540, height: 14), withAttributes: mutedAttrs)
            y2 += 28

            // ASHRAE Std 211 End-Use Disaggregation & 90-100% Reconciliation
            let reconBadge = baseline.siteKBtuTotal > 0
                ? String(format: "%.1f%% RECONCILED (TARGET 90-100%%)", baseline.reconciliationPercent)
                : "MODEL ESTIMATE (IMPORT BILLS TO RECONCILE)"
            "6. ASHRAE STANDARD 211 END-USE DISAGGREGATION  ·  \(reconBadge)".draw(in: CGRect(x: 36, y: y2, width: 540, height: 16), withAttributes: secAttrs)
            y2 += 20
            for slice in baseline.endUseSlices {
                let rowText = String(format: "%-40@ %-13@ %5.1f%%  (%@ kBtu/yr)",
                                     String(slice.label.prefix(39)),
                                     slice.fuelLabel,
                                     slice.sharePercent,
                                     Int(slice.estimatedKBtu.rounded()).formatted())
                rowText.draw(in: CGRect(x: 36, y: y2, width: 540, height: 14), withAttributes: monoAttrs)
                y2 += 15
            }
            y2 += 14

            // Equipment Inventory + Water Fixtures + RCx Observations
            "7. BASE BUILDING EQUIPMENT INVENTORY, WATER FIXTURES & RCx OBSERVATIONS".draw(in: CGRect(x: 36, y: y2, width: 540, height: 16), withAttributes: secAttrs)
            y2 += 20
            "TAG / EQUIPMENT              ZONE                  MAKE / MODEL            CAPACITY / SPEC            TIME".draw(in: CGRect(x: 36, y: y2, width: 540, height: 14), withAttributes: monoAttrs)
            y2 += 15
            for eq in building.equipmentInventory.prefix(10) {
                let line = String(format: "%-28@ %-21@ %-23@ %-26@ %@",
                                  String(eq.tagName.prefix(27)),
                                  String(eq.roomOrZone.prefix(20)),
                                  String("\(eq.manufacturer) \(eq.modelNumber)".prefix(22)),
                                  String(eq.capacityLabel.prefix(25)),
                                  eq.walkTimestamp)
                line.draw(in: CGRect(x: 36, y: y2, width: 540, height: 14), withAttributes: monoAttrs)
                y2 += 15
            }
            y2 += 10
            if !building.waterFixtures.isEmpty {
                let wfLine = "Water Fixtures Logged: " + building.waterFixtures.map { "\($0.quantity)x \($0.kind.displayName) (\($0.flowRateValue) \($0.flowRateUnit), \($0.roomOrZone))" }.joined(separator: "  |  ")
                wfLine.draw(in: CGRect(x: 36, y: y2, width: 540, height: 28), withAttributes: bodyAttrs)
                y2 += 32
            }
            if !building.rcxFindings.isEmpty {
                "ASHRAE Guideline 0.2 RCx Findings:".draw(in: CGRect(x: 36, y: y2, width: 540, height: 14), withAttributes: boldAttrs)
                y2 += 15
                for r in building.rcxFindings.prefix(4) {
                    "- [\(r.walkTimestamp) · \(r.roomOrZone)] \(r.title): \(r.observation)".draw(in: CGRect(x: 36, y: y2, width: 540, height: 24), withAttributes: mutedAttrs)
                    y2 += 24
                }
            }
            drawFooter(pageNum: 2)

            // ===================== PAGE 3: ECM FINANCIAL SCHEDULE, 3-GATE FILING & PRIVACY LEDGER =====================
            ctx.beginPage()
            drawHeader(ctx: ctx, pageNum: 3, subtitle: "ECM FINANCIALS, LADBS GATES & PRIVACY LEDGER")

            "8. ASHRAE LEVEL II ECM & GUIDELINE 0.2 RCx FINANCIAL SCHEDULE".draw(in: CGRect(x: 36, y: 92, width: 540, height: 16), withAttributes: secAttrs)
            var y3: CGFloat = 114
            "CODE    MEASURE TITLE                                 SAVINGS/YR     EST. CAPEX    PAYBACK   MTCO2e".draw(in: CGRect(x: 36, y: y3, width: 540, height: 14), withAttributes: monoAttrs)
            y3 += 16
            for m in measures.prefix(6) {
                let line = String(format: "%-7@ %-45@ $%9@    $%9@   %5.1f yr  %5.1f",
                                  m.code,
                                  String(m.title.prefix(44)),
                                  Int(m.annualCostSavingsUSD.rounded()).formatted(),
                                  Int(m.estimatedCapexUSD.rounded()).formatted(),
                                  m.simplePaybackYears,
                                  m.annualMTCO2eReduction)
                line.draw(in: CGRect(x: 36, y: y3, width: 540, height: 14), withAttributes: monoAttrs)
                y3 += 15
                "        Interactive effect: \(m.interactiveEffectNote)".draw(in: CGRect(x: 36, y: y3, width: 540, height: 13), withAttributes: mutedAttrs)
                y3 += 15
            }
            let totalSav = measures.reduce(0.0) { $0 + $1.annualCostSavingsUSD }
            let totalCap = measures.reduce(0.0) { $0 + $1.estimatedCapexUSD }
            let totalGHG = measures.reduce(0.0) { $0 + $1.annualMTCO2eReduction }
            let totalLine = String(format: "TOTAL PORTFOLIO:  $%@/yr savings   |   $%@ est. capex   |   %.1f yr blended payback   |   -%.1f MTCO2e/yr",
                                   Int(totalSav.rounded()).formatted(),
                                   Int(totalCap.rounded()).formatted(),
                                   totalCap / max(1, totalSav),
                                   totalGHG)
            patina.setFill()
            ctx.fill(CGRect(x: 36, y: y3 + 4, width: 540, height: 22))
            totalLine.draw(
                in: CGRect(x: 44, y: y3 + 8, width: 524, height: 15),
                withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: 8.6, weight: .bold), .foregroundColor: UIColor.white]
            )
            y3 += 38

            // 17-Rule DQC & LADBS 3-Gate Filing Status
            "9. 17-RULE DQC SUMMARY (\(issues.count) OPEN) & LADBS 3-GATE CHECKLIST".draw(in: CGRect(x: 36, y: y3, width: 540, height: 16), withAttributes: secAttrs)
            y3 += 18
            let gates = """
            [\(building.checklist.ladbsRegistrationFeePaid ? "X" : " ")] GATE 1 (Phase I): Pay $64.66 on ladbsservices2.lacity.org/EBEWE by June 1 (Receipt: \(building.checklist.ladbsRegistrationReceiptNumber.isEmpty ? "Pending" : building.checklist.ladbsRegistrationReceiptNumber))
            [\(building.checklist.espmDataQualityCheckerPassed ? "X" : " ")] GATE 2 (ESPM): Associate Whole Property meters & pass 12/31/\(building.reportingYear) Data Quality Checker (Admin ID: \(building.checklist.ladbsPropertyAdminID.isEmpty ? "Pending" : building.checklist.ladbsPropertyAdminID))
            [\(building.checklist.ladbsDataRequestTransmitted ? "X" : " ")] GATE 3 (LADBS): Transmit dbs.lacity.gov/benchmarking\(building.reportingYear) Data Request & verify Complied status
            """
            gates.draw(in: CGRect(x: 36, y: y3, width: 540, height: 50), withAttributes: bodyAttrs)
            y3 += 54
            for issue in issues.prefix(5) {
                "- [\(issue.ruleID) | \(issue.severity.rawValue.uppercased())] \(issue.title)".draw(in: CGRect(x: 36, y: y3, width: 540, height: 14), withAttributes: mutedAttrs)
                y3 += 14
            }

            // Phase II LP Supervision Declaration Pre-Fill + Privacy Ledger + LAMC 91.9707 Retention
            y3 = max(y3 + 12, 556)
            "10. LA EBEWE PHASE II LP DECLARATION PRE-FILL & 0B PII PRIVACY RECEIPTS".draw(in: CGRect(x: 36, y: y3, width: 540, height: 16), withAttributes: secAttrs)
            y3 += 20
            let lp = building.lpCertification
            let lpBlock = """
            Supervising CA Licensed Professional (A/C/E/M/S): \(lp.supervisingEngineerName.isEmpty ? "____________________________" : lp.supervisingEngineerName)   |   Type: \(lp.licenseType.displayName)   |   License #: \(lp.licenseNumber.isEmpty ? "____________" : lp.licenseNumber)
            [\(lp.ashraeLevelIIAcknowledged ? "X" : " ")] Acknowledges ASHRAE Level II Energy Audit conducted   [\(lp.functionalPerformanceTestingDone ? "X" : " ")] Functional Performance Testing (FPT)   [\(lp.operatorTrainingConducted ? "X" : " ")] Operator Training
            Wet-Ink Upload Filename: Decl of Compl Energy-BID\(building.normalizedBuildingID)_\(building.reportingYear + 1).pdf   |   Phase II Fee: $193.98 ($183 + 6%)
            Privacy Boundary Verification: \(building.privacyReceipts.count) tenant lease/CISR documents redacted strictly ON-DEVICE (0 Bytes raw PII sent to cloud).
            LAMC 91.9707 5-Year Record Retention: Retain all LADWP/SoCalGas bills, CISR consents, audit report, and LADBS receipts for 5 years.
            """
            lpBlock.draw(in: CGRect(x: 36, y: y3, width: 540, height: 120), withAttributes: bodyAttrs)
            drawFooter(pageNum: 3)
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
