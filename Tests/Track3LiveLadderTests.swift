import AVFoundation
import FirebaseAILogic
import XCTest
@testable import Wattwalk

final class Track3LiveLadderTests: XCTestCase {
    @MainActor
    func testLiveLadderToolRouterExecutesAllFourFunctionsAndDeduplicates() {
        var building = DemoFixtures.makeJudgeDemoBuilding()
        let initialEqCount = building.equipmentInventory.count
        let initialWaterCount = building.waterFixtures.count
        let initialRCxCount = building.rcxFindings.count

        // 1. log_equipment
        let eqCall = FunctionCallPart(
            name: "log_equipment",
            args: [
                "tag_name": .string("RTU-3"),
                "category": .string("rooftop_unit"),
                "manufacturer": .string("Carrier"),
                "capacity_label": .string("20 Tons Packaged"),
                "room_or_zone": .string("Roof Zone A"),
                "has_vfd": .bool(false),
            ],
            id: "call-eq-1"
        )
        let eqRes = LiveLadderToolRouter.execute(
            call: eqCall,
            building: &building,
            defaultRoom: "Roof Zone A",
            walkTimestamp: "00:21",
            modelName: "gemini-3.1-flash-live-preview"
        )
        XCTAssertTrue(eqRes.didMutate)
        XCTAssertEqual(eqRes.response.functionId, "call-eq-1")
        XCTAssertEqual(building.equipmentInventory.count, initialEqCount + 1)
        XCTAssertEqual(building.equipmentInventory.last?.serialNumber, "Pending nameplate photo")

        // Duplicate call should not add a duplicate item
        let eqDup = LiveLadderToolRouter.execute(
            call: eqCall,
            building: &building,
            defaultRoom: "Roof Zone A",
            walkTimestamp: "00:25",
            modelName: "gemini-3.1-flash-live-preview"
        )
        XCTAssertFalse(eqDup.didMutate)
        XCTAssertEqual(building.equipmentInventory.count, initialEqCount + 1)

        // 2. log_water_fixture
        let waterCall = FunctionCallPart(
            name: "log_water_fixture",
            args: [
                "kind": .string("restroom_faucet"),
                "quantity": .number(8),
                "flow_rate_value": .number(1.5),
                "room_or_zone": .string("Restroom 2B"),
            ],
            id: "call-wf-1"
        )
        let waterRes = LiveLadderToolRouter.execute(
            call: waterCall,
            building: &building,
            defaultRoom: "Restroom 2B",
            walkTimestamp: "00:31",
            modelName: "gemini-3.1-flash-live-preview"
        )
        XCTAssertTrue(waterRes.didMutate)
        XCTAssertEqual(waterRes.response.functionId, "call-wf-1")
        XCTAssertEqual(building.waterFixtures.count, initialWaterCount + 1)

        // 3. flag_rcx_issue
        let rcxCall = FunctionCallPart(
            name: "flag_rcx_issue",
            args: [
                "title": .string("Cooling Tower Make-Up Float Sticking"),
                "observation": .string("Continuous overflow observed into roof drain"),
                "room_or_zone": .string("Roof Zone A"),
                "linked_equipment_tag": .string("CH-1 Central Chiller"),
            ],
            id: "call-rcx-1"
        )
        let rcxRes = LiveLadderToolRouter.execute(
            call: rcxCall,
            building: &building,
            defaultRoom: "Roof Zone A",
            walkTimestamp: "00:40",
            modelName: "gemini-3.1-flash-live-preview"
        )
        XCTAssertTrue(rcxRes.didMutate)
        XCTAssertEqual(rcxRes.response.functionId, "call-rcx-1")
        XCTAssertEqual(building.rcxFindings.count, initialRCxCount + 1)

        // 4. get_remaining_site_checks
        let checksCall = FunctionCallPart(
            name: "get_remaining_site_checks",
            args: [:],
            id: "call-checks-1"
        )
        let checksRes = LiveLadderToolRouter.execute(
            call: checksCall,
            building: &building,
            defaultRoom: "Roof Zone A",
            walkTimestamp: "00:45",
            modelName: "gemini-3.1-flash-live-preview"
        )
        XCTAssertFalse(checksRes.didMutate)
        XCTAssertEqual(checksRes.response.functionId, "call-checks-1")
    }

    func testFloat32PCMBufferConversionScalesInt16Correctly() throws {
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1))
        var samples: [Int16] = [0, 16_384, -32_768]
        samples = samples.map { $0.littleEndian }
        let data = samples.withUnsafeBytes { Data($0) }

        let buffer = try XCTUnwrap(LiveLadderSessionService.makeFloat32PCMBuffer(from: data, format: format))
        XCTAssertEqual(buffer.frameLength, 3)
        let ptr = try XCTUnwrap(buffer.floatChannelData?[0])
        XCTAssertEqual(ptr[0], 0.0, accuracy: 0.0001)
        XCTAssertEqual(ptr[1], 0.5, accuracy: 0.0001)
        XCTAssertEqual(ptr[2], -1.0, accuracy: 0.0001)
    }

    @MainActor
    func testStopSessionOnFreshServiceIsSafe() {
        let service = LiveLadderSessionService()
        service.stopSession()
        service.stopSession()
        XCTAssertEqual(service.connectionState, .idle)
    }
}
