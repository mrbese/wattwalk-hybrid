import XCTest
@testable import Wattwalk

final class EBEWERulesEngineTests: XCTestCase {
    func testBuildingIDNormalization() {
        let temp = EBEWERulesEngine.normalizeBuildingID("T00021")
        XCTAssertTrue(temp.wasTemporaryID)
        XCTAssertTrue(temp.isValid12Digit)
        XCTAssertEqual(temp.normalizedID, "999000000021")

        let standard = EBEWERulesEngine.normalizeBuildingID("1234-5678-9012")
        XCTAssertFalse(standard.wasTemporaryID)
        XCTAssertTrue(standard.isValid12Digit)
        XCTAssertEqual(standard.normalizedID, "123456789012")

        let invalid = EBEWERulesEngine.normalizeBuildingID("ABC123")
        XCTAssertFalse(invalid.isValid12Digit)
    }

    func testLowOccupancyIsNotAnExemption() {
        var building = makeValidBaseBuilding()
        building.exemption.claimsLowOccupancyOnly = true

        let report = EBEWERulesEngine.evaluateEligibility(for: building)
        XCTAssertTrue(report.isCovered)
        XCTAssertTrue(report.satisfiesAB802)
        XCTAssertNotNil(report.lowOccupancyWarning)
        XCTAssertTrue(report.lowOccupancyWarning?.contains("does NOT exempt") == true)
    }

    func testSharedLADWPReadDatesPassWhileGapAndOverlapFail() {
        var building = makeValidBaseBuilding()
        building.billEntries = makeFullYearElectricBills(meter: "PM00209-00042119", gapInJuly: false, overlapInJuly: false)
        let cleanIssues = EBEWERulesEngine.validateBuilding(building)
        XCTAssertFalse(cleanIssues.contains { $0.ruleID == "PM-GAP-01" })

        building.billEntries = makeFullYearElectricBills(meter: "PM00209-00042119", gapInJuly: true, overlapInJuly: false)
        let gapIssues = EBEWERulesEngine.validateBuilding(building)
        XCTAssertTrue(gapIssues.contains { $0.ruleID == "PM-GAP-01" && $0.title.contains("Gap") })

        building.billEntries = makeFullYearElectricBills(meter: "PM00209-00042119", gapInJuly: false, overlapInJuly: true)
        let overlapIssues = EBEWERulesEngine.validateBuilding(building)
        XCTAssertTrue(overlapIssues.contains { $0.ruleID == "PM-GAP-01" && $0.title.contains("Overlap") })
    }

    func testMandatoryWaterBlocker() {
        var building = makeValidBaseBuilding()
        building.enrolledLADWPWholeBuildingWaterSync = false
        building.billEntries = makeFullYearElectricBills(meter: "PM00209-00042119", gapInJuly: false, overlapInJuly: false)

        let issues = EBEWERulesEngine.validateBuilding(building)
        XCTAssertTrue(issues.contains { $0.ruleID == "LA-WTR-01" && $0.severity == .blocker })
    }

    func testStrictEightDigitSoCalGasNaming() {
        XCTAssertTrue(EBEWERulesEngine.isStrictEightDigitSoCalGasMeter("48291037"))
        XCTAssertFalse(EBEWERulesEngine.isStrictEightDigitSoCalGasMeter("GAS-48291037"))
        XCTAssertFalse(EBEWERulesEngine.isStrictEightDigitSoCalGasMeter("4829103"))

        var building = makeValidBaseBuilding()
        building.hasPhysicalGasMeter = true
        building.billEntries.append(UtilityBillEntry(
            serviceAccountNumber: "9001122334",
            meterNumber: "SCG-48291037",
            provider: .socalGas,
            startDate: "2025-01-01",
            endDate: "2025-12-31",
            daysInPeriod: 365,
            usage: 500,
            unit: "therms",
            multiplier: 1,
            costUSD: 900,
            isEstimated: false,
            isExcludedSewerOrFire: false,
            sourcePDFName: "gas.pdf"
        ))
        let issues = EBEWERulesEngine.validateBuilding(building)
        XCTAssertTrue(issues.contains { $0.ruleID == "LA-GAS-08" && $0.severity == .blocker })
    }

    func testParkingScoreBlockerAndVacancyWarning() {
        var building = makeValidBaseBuilding()
        building.espmGrossSqFt = 50_000
        building.useDetails.completelyEnclosedParkingSqFt = 55_000
        building.useDetails.vacantGrossSqFt = 8_000

        let issues = EBEWERulesEngine.validateBuilding(building)
        XCTAssertTrue(issues.contains { $0.ruleID == "PM-PRK-01" && $0.severity == .scoreBlocker })
        XCTAssertTrue(issues.contains { $0.ruleID == "PM-VAC-01" && $0.severity == .warning })
    }

    @MainActor
    func testPrivacyRedactorScrubsAllPIIAndSendsZeroCloudBytes() async {
        let rawLease = """
        Tenant: Jane Doe
        Contact Phone: (213) 555-0199
        Email: jdoe@tenant-example.com
        Account #573-685-9912
        Section 14.3: Owner is granted annual utility consumption disclosure rights for LA EBEWE benchmarking.
        CISR [X] EPA Benchmarking
        """

        let receipt = await PrivacyRedactor.redactAndSummarize(
            rawText: rawLease,
            documentLabel: "Suite 400 Tenant Lease Utility Clause",
            buildingId: UUID(),
            workspaceCode: "la-ebewe-demo"
        )

        XCTAssertEqual(receipt.bytesSentToCloud, 0)
        XCTAssertEqual(receipt.telemetry.routingMode, .onlyOnDevice)
        XCTAssertGreaterThanOrEqual(receipt.scrubbedNamesCount, 1)
        XCTAssertGreaterThanOrEqual(receipt.scrubbedPhonesCount, 1)
        XCTAssertGreaterThanOrEqual(receipt.scrubbedEmailsCount, 1)
        XCTAssertGreaterThanOrEqual(receipt.scrubbedAccountDigitsCount, 1)
        XCTAssertFalse(receipt.redactedSummary.contains("Jane Doe"))
        XCTAssertFalse(receipt.redactedSummary.contains("555-0199"))
        XCTAssertFalse(receipt.redactedSummary.contains("jdoe@tenant-example.com"))
        XCTAssertFalse(receipt.redactedSummary.contains("573-685-9912"))
        XCTAssertTrue(receipt.hasUtilityDisclosureLeaseClause)
        XCTAssertTrue(receipt.cisrEPABenchmarkingChecked)

        let labeledReceipt = await PrivacyRedactor.redactAndSummarize(
            rawText: "Tenant Name: Jane Doe\nAccount No. 12345678\nAuthorized Signatory: John Smith",
            documentLabel: "Lease for Tenant: Jane Doe (jane@example.com)",
            buildingId: UUID(),
            workspaceCode: "la-ebewe-demo"
        )
        XCTAssertFalse(labeledReceipt.documentLabel.contains("Jane Doe"))
        XCTAssertFalse(labeledReceipt.documentLabel.contains("jane@example.com"))
        XCTAssertGreaterThanOrEqual(labeledReceipt.scrubbedAccountDigitsCount, 1)
        XCTAssertGreaterThanOrEqual(labeledReceipt.scrubbedNamesCount, 2)
    }

    func testPMGFA01CatchesEnclosedParkingNotCarvedOutFromCBC() {
        var b = makeValidBaseBuilding()
        b.cbcGrossSqFt = 84_500
        b.espmGrossSqFt = 84_500
        b.useDetails.completelyEnclosedParkingSqFt = 12_500
        let issues = EBEWERulesEngine.validateBuilding(b)
        XCTAssertTrue(issues.contains { $0.ruleID == "PM-GFA-01" })
    }

    func testDemoFixturesAndESPMExporterProduceValidOutputs() async throws {
        let building = DemoFixtures.makeJudgeDemoBuilding()
        XCTAssertEqual(building.normalizedBuildingID, "999000000021")
        XCTAssertFalse(DemoFixtures.makeLADWPElectricPlateJPEG().isEmpty)
        XCTAssertFalse(DemoFixtures.makeSoCalGasPlateJPEG().isEmpty)
        XCTAssertFalse(DemoFixtures.makeLobbyHoursSignJPEG().isEmpty)
        XCTAssertFalse(DemoFixtures.makeSampleLADWPAndSoCalGasPDF().isEmpty)

        let videoURL = try await DemoFixtures.makeSampleWalkthroughVideoURL()
        XCTAssertTrue(FileManager.default.fileExists(atPath: videoURL.path))
        try? FileManager.default.removeItem(at: videoURL)

        let csv = ESPMExporter.generatePropertySetupCSV(for: building)
        XCTAssertTrue(csv.contains("999000000021"))
        XCTAssertTrue(csv.contains("Wilshire Plaza Tower"))

        let xml = ESPMExporter.generateESPMv27XMLPreview(for: building)
        XCTAssertTrue(xml.contains("<additionalIdentifierType id=\"Los Angeles Building ID\" />"))

        let checklistPDF = ESPMExporter.generateLADBSChecklistPDF(for: building, issues: [])
        XCTAssertFalse(checklistPDF.isEmpty)
    }

    @MainActor
    func testBenchmarkStorePendingSyncAndDeleteWorkCleanly() {
        let store = BenchmarkStore(startMonitors: false)
        let custom = makeValidBaseBuilding()
        store.buildings = [custom]

        store.syncPendingLocalRecordsToFirestore()
        XCTAssertEqual(store.buildings.count, 1)

        store.deleteBuildings(at: IndexSet(integer: 0))
        XCTAssertTrue(store.buildings.isEmpty)
    }

    // MARK: - Helpers

    private func makeValidBaseBuilding() -> EBEWEBuilding {
        var building = EBEWEBuilding(
            buildingName: "Wilshire Plaza Tower",
            rawBuildingID: "T00021",
            normalizedBuildingID: "999000000021",
            address: "3500 Wilshire Blvd",
            postalCode: "90010",
            cbcGrossSqFt: 84_500,
            espmGrossSqFt: 72_000
        )
        building.enrolledLADWPWholeBuildingWaterSync = true
        building.useDetails.confirmedByUser = true
        building.checklist.ladbsRegistrationFeePaid = true
        building.checklist.espmWholeBuildingMetersAssociated = true
        return building
    }

    private func makeFullYearElectricBills(
        meter: String,
        gapInJuly: Bool,
        overlapInJuly: Bool
    ) -> [UtilityBillEntry] {
        let ranges: [(String, String)] = [
            ("2025-01-01", "2025-02-06"),
            ("2025-02-06", "2025-03-06"),
            ("2025-03-06", "2025-04-06"),
            ("2025-04-06", "2025-05-06"),
            ("2025-05-06", "2025-06-06"),
            ("2025-06-06", "2025-07-15"),
            (gapInJuly ? "2025-07-27" : (overlapInJuly ? "2025-07-10" : "2025-07-15"), "2025-08-15"),
            ("2025-08-15", "2025-09-15"),
            ("2025-09-15", "2025-10-15"),
            ("2025-10-15", "2025-11-15"),
            ("2025-11-15", "2025-12-31"),
        ]
        return ranges.map { start, end in
            UtilityBillEntry(
                serviceAccountNumber: "5736850334",
                meterNumber: meter,
                provider: .ladwpElectric,
                startDate: start,
                endDate: end,
                daysInPeriod: 31,
                usage: 24_000,
                unit: "kWh",
                multiplier: 40,
                costUSD: 4_800,
                isEstimated: false,
                isExcludedSewerOrFire: false,
                sourcePDFName: "LADWP.pdf"
            )
        }
    }
}
