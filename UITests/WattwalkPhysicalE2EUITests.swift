import XCTest

@MainActor
final class WattwalkPhysicalE2EUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func attachScreenshot(_ app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @discardableResult
    private func scrollToElement(
        _ element: XCUIElement,
        in app: XCUIApplication,
        maxSwipes: Int = 8,
        downward: Bool = true
    ) -> Bool {
        if element.exists && element.isHittable {
            return true
        }
        for _ in 0..<maxSwipes {
            if downward {
                app.swipeUp()
            } else {
                app.swipeDown()
            }
            if element.exists && element.isHittable {
                return true
            }
        }
        return element.exists
    }

    func testFullHybridFlowOnDeviceAndCloud() throws {
        let app = XCUIApplication()
        app.launchArguments.append("-WATTWALK_RESET_DEMO")
        app.launch()

        // 1. Home Screen + Live Dark/Light Theme Toggle
        let toggleTheme = app.buttons["Toggle Honed Basalt Dark or Sunlit Limestone Light"]
        XCTAssertTrue(toggleTheme.waitForExistence(timeout: 12), "Home toolbar theme button should appear")
        attachScreenshot(app, named: "01-home-initial")

        toggleTheme.tap()
        sleep(1)
        attachScreenshot(app, named: "02-home-toggled-theme")

        // Return to Dark Basalt if currently Light (or keep clean contrast)
        toggleTheme.tap()
        sleep(1)

        // 2. Launch or Continue Wilshire Plaza Tower -> Step 1 Intake
        let launchBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Wilshire'")).firstMatch
        XCTAssertTrue(launchBtn.waitForExistence(timeout: 8), "Wilshire CTA should exist on Home")
        launchBtn.tap()

        let step2Dock = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Walk'")).firstMatch
        XCTAssertTrue(step2Dock.waitForExistence(timeout: 8), "4-step floating dock should appear in Workspace")
        sleep(1)
        attachScreenshot(app, named: "03-step1-intake")

        // 3. Step 2 Walkthrough HUD -> Tap 0:19 HVAC Cue
        step2Dock.tap()
        let hvacChip = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] '0:19'")).firstMatch
        XCTAssertTrue(hvacChip.waitForExistence(timeout: 8), "Walkthrough HUD cue chips should appear")
        hvacChip.tap()
        sleep(1)
        attachScreenshot(app, named: "04-step2-hud-dark")

        // 4. Toggle VAULT OFFLINE -> Verify LOCAL CACHE (no SYNCED contradiction)
        let onlinePill = app.buttons["Online. Tap to simulate basement offline vault."]
        if onlinePill.waitForExistence(timeout: 5) {
            onlinePill.tap()
            sleep(1)
        }
        let vaultOfflinePill = app.buttons["Basement offline vault active. Tap to go online."]
        XCTAssertTrue(vaultOfflinePill.waitForExistence(timeout: 6), "Toggling offline should activate Basement Offline Vault")
        XCTAssertTrue(app.staticTexts["LOCAL CACHE"].waitForExistence(timeout: 6), "Offline mode must show LOCAL CACHE instead of SYNCED")
        attachScreenshot(app, named: "05-step2-vault-offline")

        // 5. While OFFLINE: Run On-Device Apple FM Meter Scan (2A)
        let electricBtn = app.buttons["LADWP Electric"]
        XCTAssertTrue(scrollToElement(electricBtn, in: app, maxSwipes: 3), "LADWP Electric capture button should be reachable")
        electricBtn.tap()
        let meterSerial = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'PM00209'")).firstMatch
        XCTAssertTrue(meterSerial.waitForExistence(timeout: 25), "On-device Vision + Apple FM should extract LADWP meter serial while offline")
        attachScreenshot(app, named: "06-step2a-offline-meter-scan")

        // 6. Still OFFLINE: Run ONLY_ON_DEVICE Tenant Lease PII Redaction (2B)
        let loadLeaseBtn = app.buttons["Load Sample Lease PII"]
        XCTAssertTrue(scrollToElement(loadLeaseBtn, in: app, maxSwipes: 6), "Load Sample Lease PII should be reachable")
        loadLeaseBtn.tap()
        let redactBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Redact On-Device'")).firstMatch
        XCTAssertTrue(scrollToElement(redactBtn, in: app, maxSwipes: 3), "Redact On-Device button should be reachable")
        redactBtn.tap()
        let redactedBadge = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'tokens redacted' OR label CONTAINS[c] 'REDACTED'")).firstMatch
        XCTAssertTrue(redactedBadge.waitForExistence(timeout: 25), "On-device Privacy Redactor should emit 0B cloud receipt")
        attachScreenshot(app, named: "07-step2b-privacy-0b-cloud")

        // 7. Reconnect ONLINE -> Run Live Cloud gemini-4-neon Walkthrough Cross-Check (2C)
        let restoreOnline = app.buttons["Basement offline vault active. Tap to go online."]
        if restoreOnline.exists {
            restoreOnline.tap()
            sleep(1)
        }
        let demoVideoBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Demo Video'")).firstMatch
        XCTAssertTrue(scrollToElement(demoVideoBtn, in: app, maxSwipes: 6), "10s Demo Video button should be reachable")
        demoVideoBtn.tap()
        let videoReady = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'Video Ready'")).firstMatch
        XCTAssertTrue(videoReady.waitForExistence(timeout: 20), "10s synthetic walkthrough video should generate")

        let crossCheckBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Cross-Check'")).firstMatch
        XCTAssertTrue(scrollToElement(crossCheckBtn, in: app, maxSwipes: 3), "Run Cross-Check button should be reachable")
        crossCheckBtn.tap()

        // Wait until live cloud gemini-4-neon finishes and renders actual findings (not the spinner text)
        let findingCard = app.staticTexts.matching(NSPredicate(format: "label == 'Verified' OR label == 'Upgraded' OR label == 'Go Back & Verify'")).firstMatch
        XCTAssertTrue(findingCard.waitForExistence(timeout: 75), "Live cloud gemini-4-neon Cross-Check should return real findings")
        scrollToElement(findingCard, in: app, maxSwipes: 4)
        sleep(1)
        attachScreenshot(app, named: "08-step2c-cloud-crosscheck")

        // 8. Step 3 Bills & DQC -> Run Live Cloud 6-Page PDF Parse
        let step3Dock = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Bills'")).firstMatch
        XCTAssertTrue(step3Dock.exists, "Step 03 Bills dock tab should exist")
        step3Dock.tap()
        sleep(1)

        let samplePDFBtn = app.buttons["Sample 6-Page PDF"]
        XCTAssertTrue(samplePDFBtn.waitForExistence(timeout: 8), "Sample 6-Page PDF button should appear")
        samplePDFBtn.tap()

        // Wait until live cloud gemini-4-neon PDF parse completes and populates parsed bill rows
        let zeroRowsText = app.staticTexts["Parsed Service Accounts (0 Rows)"]
        let parsedRowsPredicate = NSPredicate(format: "exists == false")
        let expectation = XCTNSPredicateExpectation(predicate: parsedRowsPredicate, object: zeroRowsText)
        let waitResult = XCTWaiter.wait(for: [expectation], timeout: 75)
        XCTAssertEqual(waitResult, .completed, "Live cloud gemini-4-neon 6-page PDF parse should populate bill rows")
        sleep(1)
        attachScreenshot(app, named: "09-step3-cloud-pdf-dqc")

        // 9. Step 4 Export & 3-Gate Filing
        let step4Dock = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Export'")).firstMatch
        XCTAssertTrue(step4Dock.exists, "Step 04 Export dock tab should exist")
        step4Dock.tap()
        sleep(1)
        attachScreenshot(app, named: "10-step4-export-top")

        let sharePDFBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Share LADBS Compliance PDF'")).firstMatch
        _ = scrollToElement(sharePDFBtn, in: app, maxSwipes: 5)
        attachScreenshot(app, named: "11-step4-export-3gate")
    }
}
