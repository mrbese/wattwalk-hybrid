import PDFKit
import simd
import XCTest
@testable import Wattwalk

final class ASHRAEAndSpatialTests: XCTestCase {
    func testPhaseIIDueDateLookupMatchesLAMCTable9708() {
        let digit1 = PhaseIIDueDateLookup.lookup(normalizedBuildingID: "999000000021")
        XCTAssertEqual(digit1?.lastDigit, 1)
        XCTAssertEqual(digit1?.dueDateLabel, "Dec 1, 2026")
        XCTAssertEqual(digit1?.isUrgentCycle, true)

        let digit3 = PhaseIIDueDateLookup.lookup(normalizedBuildingID: "999000000023")
        XCTAssertEqual(digit3?.dueDateLabel, "Dec 1, 2027")
        XCTAssertEqual(digit3?.isUrgentCycle, false)

        let digit9 = PhaseIIDueDateLookup.lookup(normalizedBuildingID: "999000000029")
        XCTAssertEqual(digit9?.dueDateLabel, "Dec 1, 2030")
    }

    func testShoelacePolygonAreaMathForLShapedCommercialSuite() {
        // 10m x 10m square minus 5m x 5m cutout = 75 m^2 = 807.29 sq ft -> 807 sq ft
        let corners: [SIMD3<Float>] = [
            SIMD3<Float>(0, 0, 0),
            SIMD3<Float>(10, 0, 0),
            SIMD3<Float>(10, 0, 5),
            SIMD3<Float>(5, 0, 5),
            SIMD3<Float>(5, 0, 10),
            SIMD3<Float>(0, 0, 10),
        ]
        let sqFt = RoomPlanSpatialService.shoelaceAreaSqFt(corners: corners)
        XCTAssertEqual(sqFt, 807)
    }

    func testSpatialReconciliationCarvesOutEnclosedParking() {
        let building = DemoFixtures.makeJudgeDemoBuilding()
        let summary = RoomPlanSpatialService.summarize(building: building)
        XCTAssertEqual(summary.totalZoneSqFt, 84_500)
        XCTAssertEqual(summary.espmBuildingZoneSqFt, 72_000)
        XCTAssertEqual(summary.enclosedParkingSqFt, 12_500)
        XCTAssertEqual(summary.percentCooled, 93)
        XCTAssertEqual(summary.percentHeated, 93)
        XCTAssertTrue(summary.parkingCarvedOutCleanly)
    }

    @MainActor
    func testOfflineVoiceDictationParsesEquipmentWaterAndRCx() {
        let transcript = "Mechanical Room B1: 150-ton Trane chiller, dual 25 HP pumps no VFD, 48 2x4 T8 troffers; Restroom 2B: 6 toilets 1.6 gpf, 4 urinals 1.0 gpf; economizer damper stuck open."
        let parsed = VoiceDictationService.parseDictationOffline(
            transcript: transcript,
            roomOrZone: "Mechanical Room B1",
            walkTimestamp: "00:12"
        )
        XCTAssertGreaterThanOrEqual(parsed.equipment.count, 3)
        XCTAssertEqual(parsed.fixtures.count, 2)
        XCTAssertEqual(parsed.rcx.count, 1)
        XCTAssertTrue(parsed.rcx[0].title.contains("Economizer damper"))

        // Verify voice parser never fabricates nameplate model/serial numbers that were not spoken
        for item in parsed.equipment {
            XCTAssertFalse(item.modelNumber.contains("CVHE-150"), "Must not fabricate model CVHE-150")
            XCTAssertFalse(item.modelNumber.contains("50XC-A15"), "Must not fabricate model 50XC-A15")
            XCTAssertFalse(item.serialNumber.hasPrefix("TRN-"), "Must not fabricate Trane serial")
            XCTAssertFalse(item.serialNumber.hasPrefix("BG-"), "Must not fabricate pump serial")
        }
    }

    func testUnifiedAnnualizedSiteEUIAcrossPartialAndFullYearBills() {
        var building = DemoFixtures.makeJudgeDemoBuilding()
        // 36-day electric bill + 31-day gas bill (same partial-year pattern as 6-page sample PDF)
        building.billEntries = [
            UtilityBillEntry(
                serviceAccountNumber: "5736850334",
                meterNumber: "PM00209-00042119",
                provider: .ladwpElectric,
                startDate: "2025-01-01",
                endDate: "2025-02-06",
                daysInPeriod: 36,
                usage: 48_400,
                unit: "kWh",
                multiplier: 40,
                costUSD: 9_680,
                isEstimated: false,
                isExcludedSewerOrFire: false,
                sourcePDFName: "partial.pdf"
            ),
            UtilityBillEntry(
                serviceAccountNumber: "9001122334",
                meterNumber: "48291037",
                provider: .socalGas,
                startDate: "2025-01-01",
                endDate: "2025-02-01",
                daysInPeriod: 31,
                usage: 1_420,
                unit: "therms",
                multiplier: 1,
                costUSD: 2_130,
                isEstimated: false,
                isExcludedSewerOrFire: false,
                sourcePDFName: "partial.pdf"
            ),
        ]

        let singleTruthEUI = ASHRAE211Engine.annualizedSiteEUI(for: building)
        let baseline = ASHRAE211Engine.computeBaseline(for: building)
        XCTAssertTrue(baseline.hasBilledData)
        XCTAssertEqual(singleTruthEUI, baseline.siteEUI, accuracy: 0.01, "Home card and ASHRAE baseline must share identical annualized Site EUI")
        XCTAssertGreaterThan(baseline.siteEUI, 40.0)
    }

    @MainActor
    func testPendingVideoCrossCheckQueuedCountAndPersistenceRoundTrip() throws {
        var building = DemoFixtures.makeJudgeDemoBuilding()
        building.pendingVideoCrossCheck = true
        let encoded = try JSONEncoder().encode(building)
        let decoded = try JSONDecoder().decode(EBEWEBuilding.self, from: encoded)
        XCTAssertTrue(decoded.pendingVideoCrossCheck)

        let store = BenchmarkStore(startMonitors: false)
        store.buildings = [decoded]
        XCTAssertEqual(store.totalQueuedItemsCount, 1)
    }

    func testASHRAE211ReconciliationAnd3PagePDFAndBuildingSyncXML() {
        var building = DemoFixtures.makeJudgeDemoBuilding()
        // Populate sample annual bills for electric, gas, and water
        building.billEntries = [
            UtilityBillEntry(
                serviceAccountNumber: "5736850334",
                meterNumber: "PM00209-00042119",
                provider: .ladwpElectric,
                startDate: "2025-01-01",
                endDate: "2025-12-31",
                daysInPeriod: 365,
                usage: 533_920,
                unit: "kWh",
                multiplier: 40,
                costUSD: 106_784,
                isEstimated: false,
                isExcludedSewerOrFire: false,
                sourcePDFName: "sample.pdf"
            ),
            UtilityBillEntry(
                serviceAccountNumber: "9001122334",
                meterNumber: "48291037",
                provider: .socalGas,
                startDate: "2025-01-01",
                endDate: "2025-12-31",
                daysInPeriod: 365,
                usage: 10_440,
                unit: "therms",
                multiplier: 1,
                costUSD: 15_660,
                isEstimated: false,
                isExcludedSewerOrFire: false,
                sourcePDFName: "sample.pdf"
            ),
            UtilityBillEntry(
                serviceAccountNumber: "5736850502",
                meterNumber: "90126258",
                provider: .ladwpWater,
                startDate: "2025-01-01",
                endDate: "2025-12-31",
                daysInPeriod: 365,
                usage: 6_345,
                unit: "HCF",
                multiplier: 1,
                costUSD: 44_415,
                isEstimated: false,
                isExcludedSewerOrFire: false,
                sourcePDFName: "sample.pdf"
            ),
        ]

        let baseline = ASHRAE211Engine.computeBaseline(for: building)
        XCTAssertTrue(baseline.passesASHRAE211Balance, "ASHRAE Std 211 end-use balance should reconcile within 90-100%")
        XCTAssertGreaterThan(baseline.siteEUI, 30)
        XCTAssertGreaterThan(baseline.annualMTCO2e, 100)

        let measures = ASHRAE211Engine.generateDeterministicMeasures(for: building, baseline: baseline)
        XCTAssertEqual(measures.count, 5)
        XCTAssertTrue(measures.allSatisfy { $0.simplePaybackYears > 0 && $0.annualCostSavingsUSD > 0 })

        let pdfData = ESPMExporter.generateLADBSChecklistPDF(for: building, issues: EBEWERulesEngine.validateBuilding(building))
        let pdfDoc = PDFDocument(data: pdfData)
        XCTAssertEqual(pdfDoc?.pageCount, 3, "Auditor Compliance Dossier PDF must contain 3 structured pages")
        let pdfAttachment = XCTAttachment(data: pdfData, uniformTypeIdentifier: "com.adobe.pdf")
        pdfAttachment.name = "Wattwalk_Compliance_ASHRAE211.pdf"
        pdfAttachment.lifetime = .keepAlways
        add(pdfAttachment)

        let bsXML = ESPMExporter.generateBuildingSyncXML(for: building)
        XCTAssertTrue(bsXML.contains("<auc:BuildingSync"))
        XCTAssertTrue(bsXML.contains("Level 2: Energy Survey and Analysis"))
        XCTAssertTrue(bsXML.contains("<auc:Measures>"))

        let csv = ESPMExporter.generatePropertySetupCSV(for: building)
        XCTAssertTrue(csv.contains("Percent That Can Be Heated"))
        XCTAssertTrue(csv.contains("Percent That Can Be Cooled"))
        XCTAssertTrue(csv.contains("Window-to-Wall Ratio (%)"))
    }
}
