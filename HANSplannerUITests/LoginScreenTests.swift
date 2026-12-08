import XCTest

final class LoginScreenTests: XCTestCase {
    func testLoginScreenLaunchesInSimulator() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["HANSplanner"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["Email"].exists)
        XCTAssertTrue(app.secureTextFields["Password"].exists)
        XCTAssertTrue(app.buttons["Sign in"].exists)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "HANSplanner login screen"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
