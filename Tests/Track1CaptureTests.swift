import XCTest
@testable import Wattwalk

final class Track1CaptureTests: XCTestCase {
    @MainActor
    func testChillerPlateOfflineScanExtractsStructuredFieldsWithoutFabrication() async {
        let chillerJPEG = DemoFixtures.makeChillerPlateJPEG()
        XCTAssertFalse(chillerJPEG.isEmpty)

        let output = await HybridAI.scanEquipmentPlate(
            imageData: chillerJPEG,
            roomOrZone: "Mechanical Room B1",
            walkTimestamp: "00:11",
            isOnline: false
        )

        XCTAssertEqual(output.item.category, .chiller)
        XCTAssertEqual(output.item.manufacturer.lowercased(), "trane")
        XCTAssertTrue(output.item.modelNumber.contains("CVHE-150"))
        XCTAssertTrue(output.item.serialNumber.contains("L24K08912"))
        XCTAssertTrue(output.item.hasVFD)
        // On-device Apple FM completes clear plates locally ($0); Vision fallback queues when Apple FM is absent.
        XCTAssertTrue(output.item.captureStatus == .done || output.item.captureStatus == .queuedForCloud)
        XCTAssertEqual(output.item.telemetry.costLabel, "$0")
    }

    @MainActor
    func testGlaredRTUPlateQueuesForCloudWithoutFabricatingSerials() async {
        let glaredJPEG = DemoFixtures.makeGlaredRTUPlateJPEG()
        XCTAssertFalse(glaredJPEG.isEmpty)

        let output = await HybridAI.scanEquipmentPlate(
            imageData: glaredJPEG,
            roomOrZone: "Roof Zone A",
            walkTimestamp: "00:14",
            isOnline: false
        )

        XCTAssertEqual(output.item.category, .rooftopUnit)
        XCTAssertEqual(output.item.manufacturer.lowercased(), "carrier")
        XCTAssertEqual(output.item.modelNumber, "Verify on nameplate")
        XCTAssertEqual(output.item.serialNumber, "Verify on nameplate")
        XCTAssertEqual(output.item.captureStatus, .queuedForCloud)
        XCTAssertNotNil(output.item.qualityFlag)
    }

    @MainActor
    func testEquipmentItemBackwardsCompatibleDecodingAndQueuedCount() throws {
        var building = DemoFixtures.makeJudgeDemoBuilding()
        let chiller = HybridAI.heuristicEquipmentFromOCR(
            ocr: "TAG: CH-2 TRANE MODEL: CVHE-150 SERIAL: L24K08912 150 TONS 460V VFD",
            roomOrZone: "Mechanical Room B1",
            walkTimestamp: "00:15",
            isOnline: false
        ).item
        building.equipmentInventory.append(chiller)

        let data = try JSONEncoder().encode(building)
        let decoded = try JSONDecoder().decode(EBEWEBuilding.self, from: data)
        XCTAssertEqual(decoded.equipmentInventory.last?.captureStatus, .queuedForCloud)

        let store = BenchmarkStore(startMonitors: false)
        store.buildings = [decoded]
        XCTAssertEqual(store.totalQueuedItemsCount, 1)
    }

    @MainActor
    func testCroppedTextRegionAndWeatherMasterGuardAndARcxFlagCoverage() async {
        let chillerJPEG = DemoFixtures.makeChillerPlateJPEG()
        let cropped = await LocalOCR.croppedTextRegionJPEG(from: chillerJPEG)
        XCTAssertNotNil(cropped)

        let productWordOnly = HybridAI.heuristicEquipmentFromOCR(
            ocr: "CARRIER WEATHERMASTER PACKAGED ROOFTOP UNIT GLARE OBSCURED",
            roomOrZone: "Roof Zone A",
            walkTimestamp: "00:18",
            isOnline: false
        )
        XCTAssertEqual(productWordOnly.item.modelNumber, "Verify on nameplate")
        XCTAssertEqual(productWordOnly.item.serialNumber, "Verify on nameplate")
        XCTAssertEqual(productWordOnly.item.captureStatus, .queuedForCloud)
        XCTAssertNotNil(productWordOnly.item.qualityFlag)

        var building = DemoFixtures.makeJudgeDemoBuilding()
        building.equipmentInventory = [productWordOnly.item]
        let flaggedBefore = BeforeYouLeaveEvaluator.evaluate(building: building).first { $0.id == "arcx-flags" }
        XCTAssertEqual(flaggedBefore?.isCovered, false)

        building.equipmentInventory[0].qualityFlag = nil
        let flaggedAfter = BeforeYouLeaveEvaluator.evaluate(building: building).first { $0.id == "arcx-flags" }
        XCTAssertEqual(flaggedAfter?.isCovered, true)
    }

    @MainActor
    func testForcedCloudFallbackKeepsClearPlateQueuedWithErrorReason() {
        let clearOCR = "TAG: CH-2 TRANE MODEL: CVHE-150 SERIAL: L24K08912 150 TONS 460V VFD"

        let failedUpgrade = HybridAI.heuristicEquipmentFromOCR(
            ocr: clearOCR,
            roomOrZone: "Mechanical Room B1",
            walkTimestamp: "00:22",
            isOnline: true,
            cloudAttemptError: "Cloud upgrade failed: quota exceeded",
            forceQueueOnFallback: true
        )
        XCTAssertEqual(failedUpgrade.item.captureStatus, .queuedForCloud)
        XCTAssertEqual(failedUpgrade.item.telemetry.fallbackReason, "Cloud upgrade failed: quota exceeded")

        let forcedQueueWithoutError = HybridAI.heuristicEquipmentFromOCR(
            ocr: clearOCR,
            roomOrZone: "Mechanical Room B1",
            walkTimestamp: "00:23",
            isOnline: true,
            forceQueueOnFallback: true
        )
        XCTAssertEqual(forcedQueueWithoutError.item.captureStatus, .queuedForCloud)
    }
}
