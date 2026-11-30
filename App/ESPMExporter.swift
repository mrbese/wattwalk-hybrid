import Foundation
import UIKit

/// Generates EPA ESPM Property CSV, Single-Meter Copy-Paste TSV grids, complete ESPM v27.0 XML,
/// DOE BuildingSync v2.5 XML, and a structured 3-Page LA EBEWE Phase I + ASHRAE Level II Compliance Dossier PDF
/// with true fixed-column layout and footer overflow guards.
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

    /// Exports DOE BuildingSync v2.5 XML aligned with ASHRAE Standard 211 (FloorAreas, Sections, Measures, Report).
    static func generateBuildingSyncXML(for building: EBEWEBuilding) -> String {
        let spatial = RoomPlanSpatialService.summarize(building: building)
        let baseline = ASHRAE211Engine.computeBaseline(for: building)
        let measures = building.ashraeMeasures.isEmpty
            ? ASHRAE211Engine.generateDeterministicMeasures(for: building, baseline: baseline)
            : building.ashraeMeasures

        let sectionBlocks = building.spatialZones.enumerated().map { idx, z in
            let floorAreaType: String
            if z.conditioning.isParkingCarveOut || z.conditioning == .unconditioned {
                floorAreaType = "Unconditioned"
            } else {
                floorAreaType = "Conditioned"
            }
            return """
                <auc:Section ID="Section-\(idx + 1)">
                  <auc:SectionType>\(xmlEscape(z.spaceUseLabel))</auc:SectionType>
                  <auc:FloorAreas>
                    <auc:FloorArea>
                      <auc:FloorAreaType>\(floorAreaType)</auc:FloorAreaType>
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
                          <auc:FloorAreaValue>\(spatial.heatedAndCooledSqFt + spatial.heatedOnlySqFt + spatial.cooledOnlySqFt)</auc:FloorAreaValue>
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

    private struct PDFColumn {
        let text: String
        let x: CGFloat
        let width: CGFloat
        let alignment: NSTextAlignment
    }

    /// Generates an Auditor-Grade 3-Page LA EBEWE Phase I + ASHRAE Standard 211 Level II Compliance Dossier PDF.
    static func generateLADBSChecklistPDF(
        for building: EBEWEBuilding,
        issues: [ValidationIssue],
        cloudModelName: String = "gemini-4-neon"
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
        let rowStripe = UIColor(red: 0.975, green: 0.97, blue: 0.955, alpha: 1)
        let headerBar = UIColor(red: 0.91, green: 0.89, blue: 0.86, alpha: 1)
        let inkMuted = UIColor(red: 0.36, green: 0.35, blue: 0.33, alpha: 1)
        let maxContentY: CGFloat = 744

        let h1Attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 15.5, weight: .bold), .foregroundColor: UIColor.white]
        let secAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 10.8, weight: .bold), .foregroundColor: copper]
        let bodyAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 9.2, weight: .regular), .foregroundColor: basalt]
        let boldAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 9.2, weight: .bold), .foregroundColor: basalt]
        let mutedAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 8.2, weight: .regular), .foregroundColor: inkMuted]

        func cellAttrs(font: UIFont, color: UIColor, align: NSTextAlignment) -> [NSAttributedString.Key: Any] {
            let p = NSMutableParagraphStyle()
            p.alignment = align
            p.lineBreakMode = .byTruncatingTail
            return [.font: font, .foregroundColor: color, .paragraphStyle: p]
        }

        let tableHeaderFont = UIFont.monospacedSystemFont(ofSize: 7.8, weight: .bold)
        let tableCellFont = UIFont.monospacedSystemFont(ofSize: 8.2, weight: .regular)

        func drawTableHeader(ctx: UIGraphicsPDFRendererContext, cols: [PDFColumn], y: CGFloat) -> CGFloat {
            headerBar.setFill()
            ctx.fill(CGRect(x: 36, y: y, width: 540, height: 16))
            for c in cols {
                c.text.draw(
                    in: CGRect(x: c.x, y: y + 3, width: c.width, height: 12),
                    withAttributes: cellAttrs(font: tableHeaderFont, color: basalt, align: c.alignment)
                )
            }
            return y + 17
        }

        func drawTableRow(ctx: UIGraphicsPDFRendererContext, cols: [PDFColumn], y: CGFloat, striped: Bool) -> CGFloat {
            if striped {
                rowStripe.setFill()
                ctx.fill(CGRect(x: 36, y: y, width: 540, height: 15))
            }
            for c in cols {
                c.text.draw(
                    in: CGRect(x: c.x, y: y + 2, width: c.width, height: 12),
                    withAttributes: cellAttrs(font: tableCellFont, color: basalt, align: c.alignment)
                )
            }
            return y + 16
        }

        func drawHeader(ctx: UIGraphicsPDFRendererContext, pageNum: Int, subtitle: String) {
            basalt.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 612, height: 70))
            copper.setFill()
            ctx.fill(CGRect(x: 0, y: 70, width: 612, height: 3))
            "WATTWALK  |  LA EBEWE & ASHRAE LEVEL II COMPLIANCE DOSSIER".draw(
                in: CGRect(x: 36, y: 16, width: 540, height: 22),
                withAttributes: h1Attrs
            )
            let leftSubFont = UIFont.monospacedSystemFont(ofSize: 8.0, weight: .medium)
            let subColor = UIColor(white: 0.86, alpha: 1)
            "\(building.buildingName.uppercased()) · ID \(building.normalizedBuildingID) · \(subtitle)".draw(
                in: CGRect(x: 36, y: 43, width: 454, height: 15),
                withAttributes: cellAttrs(font: leftSubFont, color: subColor, align: .left)
            )
            "PAGE \(pageNum) OF 3".draw(
                in: CGRect(x: 496, y: 43, width: 80, height: 15),
                withAttributes: cellAttrs(font: leftSubFont, color: UIColor.white, align: .right)
            )
        }

        func drawFooter(ctx: UIGraphicsPDFRendererContext, pageNum: Int) {
            headerBar.setFill()
            ctx.fill(CGRect(x: 36, y: 754, width: 540, height: 0.75))
            let leftText = "Wattwalk Hybrid AI (Apple FM + Firebase AI Logic \(cloudModelName))  ·  0B Raw Tenant PII to Cloud"
            leftText.draw(
                in: CGRect(x: 36, y: 760, width: 460, height: 14),
                withAttributes: cellAttrs(font: UIFont.systemFont(ofSize: 8.0, weight: .regular), color: inkMuted, align: .left)
            )
            "Page \(pageNum) of 3".draw(
                in: CGRect(x: 500, y: 760, width: 76, height: 14),
                withAttributes: cellAttrs(font: UIFont.systemFont(ofSize: 8.0, weight: .semibold), color: inkMuted, align: .right)
            )
        }

        return renderer.pdfData { ctx in
            // ===================== PAGE 1: EXECUTIVE SUMMARY & SPATIAL RECONCILIATION =====================
            ctx.beginPage()
            drawHeader(ctx: ctx, pageNum: 1, subtitle: "EXECUTIVE SUMMARY & SPATIAL AUDIT")

            subtleBg.setFill()
            ctx.fill(CGRect(x: 36, y: 86, width: 540, height: 88))
            "1. PROPERTY PROFILE & LA EBEWE DEADLINES".draw(in: CGRect(x: 46, y: 94, width: 520, height: 15), withAttributes: secAttrs)
            let phase2Line = dueInfo.map { "Phase II A/RCx (5-Yr Cycle): Due \($0.dueDateLabel) ($193.98 LADBS Fee, LAMC Table 91.9708.2)" } ?? "Phase II A/RCx: Check Building ID"
            let profile = """
            Property: \(building.buildingName)   |   Primary Use: \(building.primaryType.displayName)   |   Year Built: \(building.yearBuilt)   |   Occupancy: \(building.occupancyPercent)%
            Address: \(building.address), Los Angeles, CA \(building.postalCode)   |   12-Digit LADBS ID: \(building.normalizedBuildingID) (input: \(building.rawBuildingID))
            Phase I Benchmarking (Annual): Reporting Year \(building.reportingYear), Due June 1 ($64.66 LADBS Fee)
            \(phase2Line)
            """
            profile.draw(in: CGRect(x: 46, y: 112, width: 520, height: 58), withAttributes: bodyAttrs)

            "2. ASHRAE STANDARD 211 ENERGY, WATER & CARBON SCORECARD".draw(in: CGRect(x: 36, y: 186, width: 540, height: 15), withAttributes: secAttrs)
            let kpis: [(String, String)] = [
                ("SITE EUI", String(format: "%.1f kBtu/ft²", baseline.siteEUI)),
                ("SOURCE EUI", String(format: "%.1f kBtu/ft²", baseline.sourceEUI)),
                ("ENERGY COST (ECI)", baseline.hasBilledData ? String(format: "$%.2f /ft²", baseline.energyCostIndexUSDPerSqFt) : "Import bills"),
                ("WATER (WUI)", baseline.hasBilledData ? String(format: "%.1f gal/ft²", baseline.waterUseIntensityGalPerSqFt) : "Import bills"),
                ("CARBON (GHGI)", baseline.hasBilledData ? String(format: "%.0f MTCO2e", baseline.annualMTCO2e) : "Import bills"),
                ("LIGHTING (LPD)", String(format: "%.2f W/ft²", baseline.lightingPowerDensityWPerSqFt)),
            ]
            for (idx, kpi) in kpis.enumerated() {
                let col = idx % 3
                let row = idx / 3
                let rect = CGRect(x: 36 + CGFloat(col) * 184, y: 206 + CGFloat(row) * 44, width: 172, height: 38)
                subtleBg.setFill()
                ctx.fill(rect)
                kpi.0.draw(in: CGRect(x: rect.minX + 10, y: rect.minY + 5, width: 152, height: 12), withAttributes: mutedAttrs)
                kpi.1.draw(in: CGRect(x: rect.minX + 10, y: rect.minY + 19, width: 152, height: 15), withAttributes: boldAttrs)
            }

            "3. CONDITIONED AREA, PARKING CARVE-OUT & WALKTHROUGH PROPERTY USE COUNTS".draw(in: CGRect(x: 36, y: 306, width: 540, height: 15), withAttributes: secAttrs)
            let areaSummary = """
            CBC GFA (Incl. Parking): \(building.cbcGrossSqFt.formatted()) ft²   |   ESPM GFA (Excl. Parking): \(building.espmGrossSqFt.formatted()) ft²   |   Parking Carved Out: \(spatial.enclosedParkingSqFt.formatted()) ft²
            Conditioned: \(spatial.heatedAndCooledSqFt.formatted()) ft² (\(spatial.percentHeated)% Heated / \(spatial.percentCooled)% Cooled)   |   Unconditioned: \(spatial.unconditionedSqFt.formatted()) ft²   |   WWR: \(spatial.weightedWWRPercent)%
            Use Counts: \(Int(building.useDetails.weeklyOperatingHours)) hrs/wk  ·  \(building.useDetails.workersOnMainShift) workers  ·  \(building.useDetails.numberOfComputers) PCs  ·  \(building.useDetails.commercialRefrigerationUnits) comm. fridges  ·  \(building.useDetails.walkInCoolerCount) walk-in coolers  ·  \(building.useDetails.vacantGrossSqFt.formatted()) ft² vacant
            """
            areaSummary.draw(in: CGRect(x: 36, y: 325, width: 540, height: 48), withAttributes: bodyAttrs)

            var y: CGFloat = 378
            y = drawTableHeader(ctx: ctx, cols: [
                PDFColumn(text: "ZONE NAME", x: 40, width: 196, alignment: .left),
                PDFColumn(text: "CONDITIONING", x: 240, width: 130, alignment: .left),
                PDFColumn(text: "AREA (FT²)", x: 374, width: 64, alignment: .right),
                PDFColumn(text: "WWR", x: 442, width: 34, alignment: .right),
                PDFColumn(text: "SOURCE", x: 482, width: 90, alignment: .left),
            ], y: y)
            if building.spatialZones.isEmpty {
                y = drawTableRow(ctx: ctx, cols: [
                    PDFColumn(text: "\(building.primaryType.displayName) Conditioned Area", x: 40, width: 196, alignment: .left),
                    PDFColumn(text: "Heated & Cooled", x: 240, width: 130, alignment: .left),
                    PDFColumn(text: spatial.heatedAndCooledSqFt.formatted(), x: 374, width: 64, alignment: .right),
                    PDFColumn(text: "\(spatial.weightedWWRPercent)%", x: 442, width: 34, alignment: .right),
                    PDFColumn(text: "CBC/ESPM Split", x: 482, width: 90, alignment: .left),
                ], y: y, striped: false)
                if spatial.enclosedParkingSqFt > 0 {
                    y = drawTableRow(ctx: ctx, cols: [
                        PDFColumn(text: "Enclosed Parking Carve-Out", x: 40, width: 196, alignment: .left),
                        PDFColumn(text: "Enclosed Parking", x: 240, width: 130, alignment: .left),
                        PDFColumn(text: spatial.enclosedParkingSqFt.formatted(), x: 374, width: 64, alignment: .right),
                        PDFColumn(text: "0%", x: 442, width: 34, alignment: .right),
                        PDFColumn(text: "CBC/ESPM Split", x: 482, width: 90, alignment: .left),
                    ], y: y, striped: true)
                }
            } else {
                for (idx, z) in building.spatialZones.prefix(5).enumerated() {
                    if y + 16 > 480 { break }
                    y = drawTableRow(ctx: ctx, cols: [
                        PDFColumn(text: z.zoneName, x: 40, width: 196, alignment: .left),
                        PDFColumn(text: z.conditioning.displayName, x: 240, width: 130, alignment: .left),
                        PDFColumn(text: z.areaSqFt.formatted(), x: 374, width: 64, alignment: .right),
                        PDFColumn(text: "\(z.windowToWallRatioPercent)%", x: 442, width: 34, alignment: .right),
                        PDFColumn(text: z.measurementSource.badgeLabel, x: 482, width: 90, alignment: .left),
                    ], y: y, striped: idx % 2 == 1)
                }
            }

            y = max(y + 14, 492)
            "4. MULTIMODAL WALKTHROUGH CROSS-CHECK (\(cloudModelName.uppercased()))".draw(in: CGRect(x: 36, y: y, width: 540, height: 15), withAttributes: secAttrs)
            y += 18
            if let audit = building.crossCheckAudit {
                audit.overallSummary.draw(in: CGRect(x: 36, y: y, width: 540, height: 36), withAttributes: bodyAttrs)
                y += 40
                for f in audit.findings {
                    if y + 24 > maxContentY { break }
                    let ts = f.videoTimestamp.map { "[\($0)] " } ?? ""
                    let line = "- \(ts)[\(f.category.rawValue.uppercased())] \(f.title): \(f.detail)"
                    line.draw(in: CGRect(x: 36, y: y, width: 540, height: 22), withAttributes: mutedAttrs)
                    y += 24
                }
            } else {
                "Walkthrough video cross-check pending online cloud pass.".draw(in: CGRect(x: 36, y: y, width: 540, height: 16), withAttributes: mutedAttrs)
            }
            drawFooter(ctx: ctx, pageNum: 1)

            // ===================== PAGE 2: METER LEDGER, ASHRAE 211 END-USE & EQUIPMENT INVENTORY =====================
            ctx.beginPage()
            drawHeader(ctx: ctx, pageNum: 2, subtitle: "UTILITY LEDGER, END-USE BALANCE & EQUIPMENT")

            "5. WHOLE-BUILDING METER & ANNUAL CONSUMPTION LEDGER".draw(in: CGRect(x: 36, y: 86, width: 540, height: 15), withAttributes: secAttrs)
            let activeBills = building.billEntries.filter { !$0.isExcludedSewerOrFire }
            let grouped = Dictionary(grouping: activeBills, by: { "\($0.provider.displayName)|\($0.meterNumber)|\($0.unit)" })
            var y2: CGFloat = 106
            y2 = drawTableHeader(ctx: ctx, cols: [
                PDFColumn(text: "PROVIDER", x: 40, width: 112, alignment: .left),
                PDFColumn(text: "METER NUMBER", x: 156, width: 132, alignment: .left),
                PDFColumn(text: "CT", x: 292, width: 32, alignment: .right),
                PDFColumn(text: "ROWS", x: 328, width: 36, alignment: .right),
                PDFColumn(text: "ANNUAL USAGE", x: 368, width: 116, alignment: .right),
                PDFColumn(text: "ANNUAL COST", x: 488, width: 84, alignment: .right),
            ], y: y2)
            if grouped.isEmpty {
                "No parsed utility bill periods attached yet. Import LADWP/SoCalGas PDFs in Step 3.".draw(in: CGRect(x: 40, y: y2 + 3, width: 532, height: 15), withAttributes: mutedAttrs)
                y2 += 20
            } else {
                for (idx, key) in grouped.keys.sorted().prefix(6).enumerated() {
                    let rows = grouped[key] ?? []
                    let parts = key.split(separator: "|")
                    let prov = parts.count > 0 ? String(parts[0]) : ""
                    let mtr = parts.count > 1 ? String(parts[1]) : ""
                    let unit = parts.count > 2 ? String(parts[2]) : ""
                    let totalUsage = rows.reduce(0.0) { $0 + $1.usage }
                    let totalCost = rows.reduce(0.0) { $0 + $1.costUSD }
                    let mult = rows.map(\.multiplier).max() ?? 1
                    y2 = drawTableRow(ctx: ctx, cols: [
                        PDFColumn(text: prov, x: 40, width: 112, alignment: .left),
                        PDFColumn(text: mtr, x: 156, width: 132, alignment: .left),
                        PDFColumn(text: String(format: "%.0fx", mult), x: 292, width: 32, alignment: .right),
                        PDFColumn(text: "\(rows.count)", x: 328, width: 36, alignment: .right),
                        PDFColumn(text: "\(Int(totalUsage.rounded()).formatted()) \(unit)", x: 368, width: 116, alignment: .right),
                        PDFColumn(text: "$\(Int(totalCost.rounded()).formatted())", x: 488, width: 84, alignment: .right),
                    ], y: y2, striped: idx % 2 == 1)
                }
            }
            let excludedNote = "Excluded Non-Benchmark Municipal Charges (LASAN Sewer & Standby Fire): $\(Int(baseline.excludedSewerFireCostUSD.rounded()).formatted()) (Excluded per EPA/LADBS rules)"
            excludedNote.draw(in: CGRect(x: 36, y: y2 + 4, width: 540, height: 14), withAttributes: mutedAttrs)
            y2 += 26

            let reconBadge = baseline.siteKBtuTotal > 0
                ? String(format: "%.1f%% RECONCILED (TARGET 90-100%%)", baseline.reconciliationPercent)
                : "MODEL ESTIMATE (IMPORT BILLS TO RECONCILE)"
            "6. ASHRAE STANDARD 211 END-USE DISAGGREGATION  ·  \(reconBadge)".draw(in: CGRect(x: 36, y: y2, width: 540, height: 15), withAttributes: secAttrs)
            y2 += 18
            y2 = drawTableHeader(ctx: ctx, cols: [
                PDFColumn(text: "END-USE CATEGORY", x: 40, width: 256, alignment: .left),
                PDFColumn(text: "FUEL", x: 300, width: 88, alignment: .left),
                PDFColumn(text: "SHARE", x: 392, width: 56, alignment: .right),
                PDFColumn(text: "EST. ANNUAL kBtu", x: 452, width: 120, alignment: .right),
            ], y: y2)
            for (idx, slice) in baseline.endUseSlices.enumerated() {
                y2 = drawTableRow(ctx: ctx, cols: [
                    PDFColumn(text: slice.label, x: 40, width: 256, alignment: .left),
                    PDFColumn(text: slice.fuelLabel, x: 300, width: 88, alignment: .left),
                    PDFColumn(text: String(format: "%.1f%%", slice.sharePercent), x: 392, width: 56, alignment: .right),
                    PDFColumn(text: "\(Int(slice.estimatedKBtu.rounded()).formatted()) kBtu", x: 452, width: 120, alignment: .right),
                ], y: y2, striped: idx % 2 == 1)
            }
            y2 += 12

            "7. BASE BUILDING EQUIPMENT INVENTORY, WATER FIXTURES & RCx OBSERVATIONS".draw(in: CGRect(x: 36, y: y2, width: 540, height: 15), withAttributes: secAttrs)
            y2 += 18
            y2 = drawTableHeader(ctx: ctx, cols: [
                PDFColumn(text: "TAG / EQUIPMENT", x: 40, width: 140, alignment: .left),
                PDFColumn(text: "ZONE", x: 184, width: 106, alignment: .left),
                PDFColumn(text: "MAKE / MODEL", x: 294, width: 112, alignment: .left),
                PDFColumn(text: "CAPACITY / SPEC", x: 410, width: 120, alignment: .left),
                PDFColumn(text: "TIME", x: 534, width: 38, alignment: .right),
            ], y: y2)
            for (idx, eq) in building.equipmentInventory.enumerated() {
                if y2 + 16 > 645 { break }
                y2 = drawTableRow(ctx: ctx, cols: [
                    PDFColumn(text: eq.tagName, x: 40, width: 140, alignment: .left),
                    PDFColumn(text: eq.roomOrZone, x: 184, width: 106, alignment: .left),
                    PDFColumn(text: "\(eq.manufacturer) \(eq.modelNumber)", x: 294, width: 112, alignment: .left),
                    PDFColumn(text: eq.capacityLabel, x: 410, width: 120, alignment: .left),
                    PDFColumn(text: eq.walkTimestamp, x: 534, width: 38, alignment: .right),
                ], y: y2, striped: idx % 2 == 1)
            }
            y2 += 8
            if !building.waterFixtures.isEmpty && y2 + 24 <= maxContentY {
                let wfLine = "Water Fixtures: " + building.waterFixtures.map { "\($0.quantity)x \($0.kind.displayName) (\($0.flowRateValue) \($0.flowRateUnit), \($0.roomOrZone))" }.joined(separator: "  |  ")
                wfLine.draw(in: CGRect(x: 36, y: y2, width: 540, height: 22), withAttributes: bodyAttrs)
                y2 += 24
            }
            if !building.rcxFindings.isEmpty && y2 + 34 <= maxContentY {
                "ASHRAE Guideline 0.2 RCx Findings:".draw(in: CGRect(x: 36, y: y2, width: 540, height: 14), withAttributes: boldAttrs)
                y2 += 15
                for r in building.rcxFindings {
                    if y2 + 26 > maxContentY { break }
                    "- [\(r.walkTimestamp) · \(r.roomOrZone)] \(r.title): \(r.observation)".draw(in: CGRect(x: 36, y: y2, width: 540, height: 24), withAttributes: mutedAttrs)
                    y2 += 26
                }
            }
            drawFooter(ctx: ctx, pageNum: 2)

            // ===================== PAGE 3: ECM FINANCIAL SCHEDULE, 3-GATE FILING & PRIVACY LEDGER =====================
            ctx.beginPage()
            drawHeader(ctx: ctx, pageNum: 3, subtitle: "ECM FINANCIALS, LADBS GATES & PRIVACY LEDGER")

            "8. ASHRAE LEVEL II ECM & GUIDELINE 0.2 RCx FINANCIAL SCHEDULE".draw(in: CGRect(x: 36, y: 86, width: 540, height: 15), withAttributes: secAttrs)
            var y3: CGFloat = 106
            y3 = drawTableHeader(ctx: ctx, cols: [
                PDFColumn(text: "CODE", x: 40, width: 46, alignment: .left),
                PDFColumn(text: "MEASURE TITLE", x: 90, width: 236, alignment: .left),
                PDFColumn(text: "SAVINGS/YR", x: 330, width: 72, alignment: .right),
                PDFColumn(text: "EST. CAPEX", x: 406, width: 70, alignment: .right),
                PDFColumn(text: "PAYBACK", x: 480, width: 48, alignment: .right),
                PDFColumn(text: "MTCO2e", x: 532, width: 40, alignment: .right),
            ], y: y3)
            for (idx, m) in measures.prefix(6).enumerated() {
                if y3 + 29 > 365 { break }
                y3 = drawTableRow(ctx: ctx, cols: [
                    PDFColumn(text: m.code, x: 40, width: 46, alignment: .left),
                    PDFColumn(text: m.title, x: 90, width: 236, alignment: .left),
                    PDFColumn(text: "$\(Int(m.annualCostSavingsUSD.rounded()).formatted())", x: 330, width: 72, alignment: .right),
                    PDFColumn(text: "$\(Int(m.estimatedCapexUSD.rounded()).formatted())", x: 406, width: 70, alignment: .right),
                    PDFColumn(text: String(format: "%.1f yr", m.simplePaybackYears), x: 480, width: 48, alignment: .right),
                    PDFColumn(text: String(format: "%.1f", m.annualMTCO2eReduction), x: 532, width: 40, alignment: .right),
                ], y: y3, striped: idx % 2 == 1)
                let notePrefix = m.interactiveEffectNote.lowercased().hasPrefix("interactive effect")
                    ? m.interactiveEffectNote
                    : "Interactive effect: \(m.interactiveEffectNote)"
                notePrefix.draw(
                    in: CGRect(x: 90, y: y3 - 1, width: 482, height: 12),
                    withAttributes: cellAttrs(font: UIFont.systemFont(ofSize: 8.0, weight: .regular), color: inkMuted, align: .left)
                )
                y3 += 13
            }

            let totalSav = measures.reduce(0.0) { $0 + $1.annualCostSavingsUSD }
            let totalCap = measures.reduce(0.0) { $0 + $1.estimatedCapexUSD }
            let totalGHG = measures.reduce(0.0) { $0 + $1.annualMTCO2eReduction }
            let totalLine = String(format: "TOTAL PORTFOLIO: $%@/yr savings | $%@ est. capex | %.1f yr payback | -%.1f MTCO2e/yr",
                                   Int(totalSav.rounded()).formatted(),
                                   Int(totalCap.rounded()).formatted(),
                                   totalCap / max(1, totalSav),
                                   totalGHG)
            patina.setFill()
            ctx.fill(CGRect(x: 36, y: y3 + 4, width: 540, height: 22))
            totalLine.draw(
                in: CGRect(x: 44, y: y3 + 8, width: 524, height: 14),
                withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: 7.9, weight: .bold), .foregroundColor: UIColor.white]
            )
            y3 += 38

            "9. 17-RULE DQC SUMMARY (\(issues.count) OPEN) & LADBS 3-GATE CHECKLIST".draw(in: CGRect(x: 36, y: y3, width: 540, height: 15), withAttributes: secAttrs)
            y3 += 18
            let gates = """
            [\(building.checklist.ladbsRegistrationFeePaid ? "X" : " ")] GATE 1 (Phase I): Pay $64.66 on ladbsservices2.lacity.org/EBEWE by June 1 (Receipt: \(building.checklist.ladbsRegistrationReceiptNumber.isEmpty ? "Pending" : building.checklist.ladbsRegistrationReceiptNumber))
            [\(building.checklist.espmDataQualityCheckerPassed ? "X" : " ")] GATE 2 (ESPM): Associate Whole Property meters & pass 12/31/\(building.reportingYear) Data Quality Checker (Admin ID: \(building.checklist.ladbsPropertyAdminID.isEmpty ? "Pending" : building.checklist.ladbsPropertyAdminID))
            [\(building.checklist.ladbsDataRequestTransmitted ? "X" : " ")] GATE 3 (LADBS): Transmit dbs.lacity.gov/benchmarking\(building.reportingYear) Data Request & verify Complied status
            """
            gates.draw(in: CGRect(x: 36, y: y3, width: 540, height: 48), withAttributes: bodyAttrs)
            y3 += 52
            for issue in issues.prefix(5) {
                if y3 + 14 > 580 { break }
                "- [\(issue.ruleID) | \(issue.severity.rawValue.uppercased())] \(issue.title)".draw(in: CGRect(x: 36, y: y3, width: 540, height: 13), withAttributes: mutedAttrs)
                y3 += 14
            }

            y3 = max(y3 + 12, 588)
            "10. LA EBEWE PHASE II LP DECLARATION PRE-FILL & 0B PII PRIVACY RECEIPTS".draw(in: CGRect(x: 36, y: y3, width: 540, height: 15), withAttributes: secAttrs)
            y3 += 18
            let lp = building.lpCertification
            let lpBlock = """
            Supervising CA Licensed Professional (A/C/E/M/S): \(lp.supervisingEngineerName.isEmpty ? "____________________________" : lp.supervisingEngineerName)   |   Type: \(lp.licenseType.displayName)   |   License #: \(lp.licenseNumber.isEmpty ? "____________" : lp.licenseNumber)
            [\(lp.ashraeLevelIIAcknowledged ? "X" : " ")] Acknowledges ASHRAE Level II Energy Audit conducted   [\(lp.functionalPerformanceTestingDone ? "X" : " ")] Functional Performance Testing (FPT)   [\(lp.operatorTrainingConducted ? "X" : " ")] Operator Training
            Wet-Ink Upload Filename: Decl of Compl Energy-BID\(building.normalizedBuildingID)_\(building.reportingYear + 1).pdf   |   Phase II Fee: $193.98 ($183 + 6%)
            Privacy Boundary Verification: \(building.privacyReceipts.count) tenant lease/CISR documents redacted strictly ON-DEVICE (0 Bytes raw PII sent to cloud).
            LAMC 91.9707 5-Year Record Retention: Retain all LADWP/SoCalGas bills, CISR consents, audit report, and LADBS receipts for 5 years.
            """
            lpBlock.draw(in: CGRect(x: 36, y: y3, width: 540, height: min(124, maxContentY - y3)), withAttributes: bodyAttrs)
            drawFooter(ctx: ctx, pageNum: 3)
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
