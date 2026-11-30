import XCTest
@testable import Wattwalk

final class Track4SolarScreeningTests: XCTestCase {
    @MainActor
    func testOfflineSolarScreeningComputesValidPVAndPreservesAllASHRAEMeasures() async throws {
        var building = DemoFixtures.makeJudgeDemoBuilding()
        XCTAssertTrue(building.ashraeMeasures.isEmpty)

        let assessment = await SolarScreeningService.screenRooftop(building: building, isOnline: false)
        XCTAssertGreaterThan(assessment.roofGroundAreaSqFt, 10_000)
        XCTAssertGreaterThan(assessment.systemCapacityKWdc, 20.0)
        XCTAssertGreaterThan(assessment.annualEnergyAcKWh, 30_000)
        XCTAssertEqual(assessment.telemetry.costLabel, "$0")

        // First add should seed the 5 deterministic measures + ECM-PV = 6 total (never wipe existing 5)
        SolarScreeningService.upsertSolarMeasure(into: &building, assessment: assessment)
        XCTAssertEqual(building.ashraeMeasures.count, 6)
        XCTAssertTrue(building.ashraeMeasures.contains(where: { $0.code == "ECM-PV" }))
        XCTAssertTrue(building.ashraeMeasures.contains(where: { $0.code == "RCx-01" }))

        // Second add updates ECM-PV in place without duplicating
        SolarScreeningService.upsertSolarMeasure(into: &building, assessment: assessment)
        XCTAssertEqual(building.ashraeMeasures.filter { $0.code == "ECM-PV" }.count, 1)
        XCTAssertEqual(building.ashraeMeasures.count, 6)

        // JSON round-trip preserves solarAssessment
        building.solarAssessment = assessment
        let encoded = try JSONEncoder().encode(building)
        let decoded = try JSONDecoder().decode(EBEWEBuilding.self, from: encoded)
        XCTAssertEqual(decoded.solarAssessment?.maxPanelCount, assessment.maxPanelCount)
    }

    @MainActor
    func testSingleStoryWarehouseRoofExceedsMultiStoryOfficeAndRemoteConfigDefaultsMatch() async {
        var office = DemoFixtures.makeJudgeDemoBuilding()
        office.cbcGrossSqFt = 60_000
        office.primaryType = .office

        var warehouse = DemoFixtures.makeJudgeDemoBuilding()
        warehouse.cbcGrossSqFt = 60_000
        warehouse.primaryType = .warehouse

        let officeSolar = await SolarScreeningService.screenRooftop(building: office, isOnline: false)
        let warehouseSolar = await SolarScreeningService.screenRooftop(building: warehouse, isOnline: false)

        XCTAssertGreaterThan(warehouseSolar.roofGroundAreaSqFt, officeSolar.roofGroundAreaSqFt)
        XCTAssertGreaterThan(warehouseSolar.systemCapacityKWdc, officeSolar.systemCapacityKWdc)
        XCTAssertEqual(RemoteConfigService.defaultLiveModelName, "gemini-3.1-flash-live-preview")
        XCTAssertEqual(RemoteConfigService.defaultCloudModelName, "gemini-4-neon")
        XCTAssertEqual(
            RemoteConfigService.defaultSolarFunctionURL,
            "https://us-central1-fb-ailogic26vrt-3291.cloudfunctions.net/screenRooftopSolar"
        )
    }
}
