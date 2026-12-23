import XCTest

final class LensPilotUITests: XCTestCase {
    func launch(skipOnboarding: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"] + (skipOnboarding ? ["--skip-onboarding"] : [])
        app.launch(); return app
    }
    func testOnboardingOpensLabeledSimulatorCamera() {
        let app = launch()
        let next = app.buttons["onboardingContinue"]
        XCTAssertTrue(next.waitForExistence(timeout: 10)); next.tap()
        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["SIMULATED FIXTURE"].exists)
    }
    func testToolsAndReferenceScreenAreReachable() {
        let app = launch(skipOnboarding: true)
        XCTAssertTrue(app.buttons["Tools"].waitForExistence(timeout: 10)); app.buttons["Tools"].tap()
        app.buttons["Recreate a reference"].tap()
        XCTAssertTrue(app.buttons["Choose reference photograph"].waitForExistence(timeout: 5))
    }
    func testAutoCaptureCanBeCancelledImmediately() {
        let app = launch(skipOnboarding: true)
        let auto = app.buttons["autoCapture"]
        XCTAssertTrue(auto.waitForExistence(timeout: 10)); auto.tap()
        XCTAssertTrue(auto.label.contains("CANCEL")); auto.tap()
        XCTAssertFalse(auto.label.contains("CANCEL"))
    }
    func testPrivacySettingsHaveLocalHistoryControls() {
        let app = launch(skipOnboarding: true)
        app.buttons["Settings"].tap()
        app.swipeUp()
        let privacy = app.buttons["Privacy and storage"]
        if !privacy.exists { app.swipeUp() }
        XCTAssertTrue(privacy.waitForExistence(timeout: 5)); privacy.tap()
        XCTAssertTrue(app.buttons["Delete local photography history"].exists)
    }
    func testSimulatorCaptureExplainsHardwareRequirement() {
        let app = launch(skipOnboarding: true)
        let shutter = app.buttons["shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 10)); shutter.tap()
        XCTAssertTrue(app.alerts["LensPilot"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.alerts.staticTexts.containing(NSPredicate(format: "label CONTAINS 'physical iPhone'")).firstMatch.exists)
    }
}
