import XCTest
@testable import Wattwalk

final class Track2HybridToolsTests: XCTestCase {
    @MainActor
    func testFieldAuditToolContextExcludesTenantPII() async throws {
        var building = DemoFixtures.makeJudgeDemoBuilding()
        let receipt = await PrivacyRedactor.redactAndSummarize(
            rawText: DemoFixtures.makeTenantLeaseSnippetText(),
            documentLabel: "Suite 400 Lease",
            buildingId: building.id,
            workspaceCode: building.workspaceCode
        )
        building.privacyReceipts.insert(receipt, at: 0)

        let context = FieldAuditToolContext(building: building, queuedCount: 2)
        let recorder = ToolCallRecorder()

        if #available(iOS 27.0, *) {
            let readiness = try await CheckSiteReadinessTool(context: context, recorder: recorder).call(arguments: .init())
            let dqc = try await CheckDQCAndDeadlinesTool(context: context, recorder: recorder).call(arguments: .init())
            let energy = try await CheckEnergyBaselineTool(context: context, recorder: recorder).call(arguments: .init())

            XCTAssertEqual(recorder.invokedNames, ["check_site_readiness", "check_dqc_and_deadlines", "check_energy_baseline"])
            XCTAssertTrue(readiness.contains("Queued offline items awaiting Wi-Fi cloud upgrade: 2"))
            XCTAssertTrue(dqc.contains("999000000021"))
            XCTAssertTrue(dqc.contains("Dec 1, 2026"))
            XCTAssertTrue(energy.contains("Site EUI"))

            // Verify deduplication when the same tool runs twice
            _ = try await CheckSiteReadinessTool(context: context, recorder: recorder).call(arguments: .init())
            XCTAssertEqual(recorder.invokedNames, ["check_site_readiness", "check_dqc_and_deadlines", "check_energy_baseline"])

            // Ensure raw tenant PII from DemoFixtures never appears in any tool context payload.
            let combined = "\(readiness)\n\(dqc)\n\(energy)"
            XCTAssertFalse(combined.contains("Jane Doe"))
            XCTAssertFalse(combined.contains("213"))
            XCTAssertFalse(combined.contains("555-0199"))
            XCTAssertFalse(combined.contains("jdoe@tenant-example.com"))
            XCTAssertFalse(combined.contains("573-685-9912"))
        }
    }

    @MainActor
    func testOfflineCopilotStreamProducesGroundedResponse() async {
        let building = DemoFixtures.makeJudgeDemoBuilding()
        var partialCount = 0
        let reply = await HybridFieldCopilot.streamAnswer(
            question: "Can I leave the site yet?",
            building: building,
            queuedCount: 0,
            routingMode: .preferOnDevice,
            isOnline: false
        ) { _, _ in
            partialCount += 1
        }

        XCTAssertFalse(reply.text.isEmpty)
        XCTAssertGreaterThan(partialCount, 0)
        XCTAssertEqual(reply.telemetry.costLabel, "$0")
    }

    @MainActor
    func testCloudModeWhileOfflineDegradesCleanlyWithoutCrashing() async {
        let building = DemoFixtures.makeJudgeDemoBuilding()
        let reply = await HybridFieldCopilot.streamAnswer(
            question: "Check ENERGY STAR DQC readiness",
            building: building,
            queuedCount: 1,
            routingMode: .onlyInCloud,
            isOnline: false
        ) { _, _ in }

        XCTAssertFalse(reply.text.isEmpty)
        XCTAssertEqual(reply.telemetry.engine, .localVisionAndRules)
        XCTAssertEqual(reply.telemetry.costLabel, "$0")
    }

    @MainActor
    func testOnlyOnDeviceModeNeverEscalatesToCloudEvenWhenOnline() async {
        let building = DemoFixtures.makeJudgeDemoBuilding()
        let reply = await HybridFieldCopilot.streamAnswer(
            question: "Summarize site energy baseline",
            building: building,
            queuedCount: 0,
            routingMode: .onlyOnDevice,
            isOnline: true
        ) { _, _ in }

        XCTAssertFalse(reply.text.isEmpty)
        XCTAssertNotEqual(reply.telemetry.engine, .cloudGemini)
        XCTAssertEqual(reply.telemetry.costLabel, "$0")
    }
}
