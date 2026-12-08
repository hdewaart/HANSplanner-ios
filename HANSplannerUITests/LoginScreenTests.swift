import XCTest

final class LoginScreenTests: XCTestCase {
    func testLoginScreenLaunchesInSimulator() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting-reset-session"]
        app.launch()

        XCTAssertTrue(app.staticTexts["HANSplanner"].waitForExistence(timeout: 5))
        let emailField = app.textFields["login.email"]
        let passwordField = app.secureTextFields["login.password"]
        let signInButton = app.buttons["login.signIn"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        XCTAssertTrue(passwordField.isHittable)
        XCTAssertTrue(signInButton.isHittable)

        attachScreenshot(named: "HANSplanner login screen")
    }

    func testDemoLoginOpensProjectsWhenSecretsAreConfigured() throws {
        let environment = ProcessInfo.processInfo.environment
        guard
            let email = environment["HANSPLANNER_DEMO_EMAIL"], !email.isEmpty,
            let password = environment["HANSPLANNER_DEMO_PASSWORD"], !password.isEmpty
        else {
            throw XCTSkip("Configure HANSPLANNER_DEMO_EMAIL and HANSPLANNER_DEMO_PASSWORD secrets to run the demo login.")
        }

        let app = XCUIApplication()
        app.launchArguments = ["--uitesting-reset-session"]
        app.launch()
        let emailField = app.textFields["login.email"]
        let passwordField = app.secureTextFields["login.password"]
        let signInButton = app.buttons["login.signIn"]

        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        emailField.tap()
        emailField.typeText(email)
        passwordField.tap()
        passwordField.typeText(password)
        signInButton.tap()

        let projectsSearch = app.textFields["projects.search"]
        if !projectsSearch.waitForExistence(timeout: 15) {
            let verificationCodeField = app.textFields["login.verificationCode"]
            if verificationCodeField.waitForExistence(timeout: 5) {
                guard
                    let code = environment["HANSPLANNER_DEMO_2FA_CODE"],
                    !code.isEmpty
                else {
                    throw XCTSkip("Configure HANSPLANNER_DEMO_2FA_CODE to test this account's two-factor login.")
                }
                verificationCodeField.tap()
                verificationCodeField.typeText(code)
                signInButton.tap()
            }
        }

        XCTAssertTrue(projectsSearch.waitForExistence(timeout: 45))
        attachScreenshot(named: "HANSplanner Projects screen")
    }

    private func attachScreenshot(named name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
