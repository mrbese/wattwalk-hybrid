import XCTest
@testable import Wattwalk

final class SmokeTests: XCTestCase {
    @MainActor
    func testDefaultCloudModelNameIsGemini4Neon() {
        XCTAssertEqual(RemoteConfigService.defaultCloudModelName, "gemini-4-neon")
        XCTAssertEqual(RemoteConfigService.defaultDQCServerTemplateID, "ebewe-espm-dqc-audit-v1")
        XCTAssertEqual(RemoteConfigService.defaultLocalConfidenceThreshold, 82)
    }
}
