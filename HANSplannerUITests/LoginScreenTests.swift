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

    func testDemoLoginOpensCalendarWhenSecretsAreConfigured() throws {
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

        let calendarToday = app.buttons["calendar.today"]
        if !calendarToday.waitForExistence(timeout: 15) {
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

        guard calendarToday.waitForExistence(timeout: 45) else {
            let loginError = app.staticTexts["login.error"]
            let message = loginError.exists
                ? loginError.label
                : "Calendar did not open after signing in."
            attachScreenshot(named: "HANSplanner demo login failure")
            XCTFail("Demo login failed: \(message)")
            return
        }
        let savePasswordAlertDismissButton = app.alerts.buttons["Not Now"]
        if savePasswordAlertDismissButton.waitForExistence(timeout: 5) {
            savePasswordAlertDismissButton.tap()
        } else {
            let savePasswordDismissButton = app.buttons["Not Now"]
            if savePasswordDismissButton.waitForExistence(timeout: 1) {
                savePasswordDismissButton.tap()
            }
        }
        attachScreenshot(named: "HANSplanner Calendar screen")

        for period in ["day", "week", "month"] {
            let periodButton = app.buttons["calendar.period.\(period)"]
            XCTAssertTrue(periodButton.waitForExistence(timeout: 5))
            let hittableExpectation = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "isHittable == true"),
                object: periodButton
            )
            XCTAssertEqual(
                XCTWaiter.wait(for: [hittableExpectation], timeout: 5),
                .completed,
                "Calendar \(period) period button should be hittable before tapping."
            )
            periodButton.tap()
            let selectionExpectation = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "isSelected == true"),
                object: periodButton
            )
            XCTAssertEqual(
                XCTWaiter.wait(for: [selectionExpectation], timeout: 5),
                .completed,
                "Calendar \(period) period button should become selected after tapping."
            )
            if period == "day" {
                let timelineGrid = app.scrollViews["calendar.timeline.grid"]
                XCTAssertTrue(timelineGrid.waitForExistence(timeout: 5))
                let hourLabels = app.staticTexts.matching(
                    NSPredicate(
                        format: "identifier BEGINSWITH %@",
                        "calendar.timeline.hour."
                    )
                )
                let hourLabel = try XCTUnwrap(
                    hourLabels.allElementsBoundByIndex.first { $0.isHittable },
                    "The Day timeline should show at least one hittable hour label."
                )
                let initialX = hourLabel.frame.minX

                timelineGrid.swipeLeft()
                let movedLeftExpectation = XCTNSPredicateExpectation(
                    predicate: NSPredicate { _, _ in
                        hourLabel.frame.minX < initialX - 20
                    },
                    object: nil
                )
                XCTAssertEqual(
                    XCTWaiter.wait(for: [movedLeftExpectation], timeout: 5),
                    .completed,
                    "Swiping left should move the Day timeline toward later hours."
                )
                attachScreenshot(named: "HANSplanner Calendar Day swiped left")

                let leftSwipeX = hourLabel.frame.minX
                timelineGrid.swipeRight()
                let movedRightExpectation = XCTNSPredicateExpectation(
                    predicate: NSPredicate { _, _ in
                        hourLabel.frame.minX > leftSwipeX + 20
                    },
                    object: nil
                )
                XCTAssertEqual(
                    XCTWaiter.wait(for: [movedRightExpectation], timeout: 5),
                    .completed,
                    "Swiping right should move the Day timeline toward earlier hours."
                )
                attachScreenshot(named: "HANSplanner Calendar Day swiped right")
            }
            attachScreenshot(named: "HANSplanner Calendar \(period.capitalized) view")
        }

        let createEventButton = app.buttons["calendar.createEvent"]
        if createEventButton.waitForExistence(timeout: 5), createEventButton.isEnabled {
            createEventButton.tap()
            let employeeEventButton = app.buttons["calendar.createEmployee"]
            XCTAssertTrue(employeeEventButton.waitForExistence(timeout: 5))
            employeeEventButton.tap()
            XCTAssertTrue(app.navigationBars["Create employee event"].waitForExistence(timeout: 5))
            attachScreenshot(named: "HANSplanner Calendar employee event editor")
            app.navigationBars["Create employee event"].buttons["Cancel"].tap()

            for (identifier, title, screenshotName) in [
                (
                    "calendar.createRoomBooking",
                    "Create room booking",
                    "HANSplanner Calendar room booking editor"
                ),
                (
                    "calendar.createEquipment",
                    "Create equipment event",
                    "HANSplanner Calendar equipment editor"
                )
            ] {
                createEventButton.tap()
                let eventTypeButton = app.buttons[identifier]
                XCTAssertTrue(eventTypeButton.waitForExistence(timeout: 5))
                eventTypeButton.tap()
                XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
                attachScreenshot(named: screenshotName)
                if identifier == "calendar.createRoomBooking" {
                    app.buttons["calendar.booking.search"].tap()
                    XCTAssertTrue(app.navigationBars["Find booking"].waitForExistence(timeout: 5))
                    attachScreenshot(named: "HANSplanner Calendar booking lookup")
                    app.navigationBars["Find booking"].buttons["Cancel"].tap()
                    app.buttons["calendar.project.search"].tap()
                    XCTAssertTrue(app.navigationBars["Find project"].waitForExistence(timeout: 5))
                    attachScreenshot(named: "HANSplanner Calendar project lookup")
                    app.navigationBars["Find project"].buttons["Cancel"].tap()
                    let accountRelationButton = app.buttons["calendar.booking.relation.account"]
                    for _ in 0..<4 {
                        if accountRelationButton.exists { break }
                        app.swipeUp()
                    }
                    XCTAssertTrue(accountRelationButton.waitForExistence(timeout: 5))
                    XCTAssertTrue(app.buttons["calendar.booking.relation.agency"].exists)
                    XCTAssertTrue(app.buttons["calendar.booking.relation.productionCompany"].exists)
                    accountRelationButton.tap()
                    XCTAssertTrue(app.navigationBars["Find relation"].waitForExistence(timeout: 5))
                    attachScreenshot(named: "HANSplanner Calendar relation lookup")
                    app.navigationBars["Find relation"].buttons["Cancel"].tap()
                }
                app.navigationBars[title].buttons["Cancel"].tap()
            }
        }

        let searchToggle = app.buttons["calendar.search.toggle"]
        XCTAssertTrue(searchToggle.waitForExistence(timeout: 5))
        searchToggle.tap()
        let searchField = app.textFields["calendar.search.field"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.typeText("unmatched calendar query")
        attachScreenshot(named: "HANSplanner Calendar search")
        searchToggle.tap()
        XCTAssertFalse(searchField.waitForExistence(timeout: 1))

        let tabBar = app.tabBars
        let projectsTab = tabBar.buttons["Projects"]
        XCTAssertTrue(projectsTab.waitForExistence(timeout: 5))
        projectsTab.tap()
        XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: 10))
        attachScreenshot(named: "HANSplanner Projects screen")

        let relationsTab = tabBar.buttons["Relations"]
        XCTAssertTrue(relationsTab.waitForExistence(timeout: 5))
        relationsTab.tap()
        XCTAssertTrue(app.navigationBars["Relations"].waitForExistence(timeout: 10))
        attachScreenshot(named: "HANSplanner Relations screen")

        let clientsLink = app.buttons["relations.clients"]
        XCTAssertTrue(clientsLink.waitForExistence(timeout: 5))
        clientsLink.tap()
        XCTAssertTrue(app.navigationBars["Clients"].waitForExistence(timeout: 10))
        attachScreenshot(named: "HANSplanner Clients screen")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let contactsLink = app.buttons["relations.contacts"]
        XCTAssertTrue(contactsLink.waitForExistence(timeout: 5))
        contactsLink.tap()
        XCTAssertTrue(app.navigationBars["Contacts"].waitForExistence(timeout: 10))
        attachScreenshot(named: "HANSplanner Contacts screen")

        let settingsTab = tabBar.buttons["Settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 5))
        settingsTab.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        attachScreenshot(named: "HANSplanner Settings screen")

        let applicationLanguagePicker = app.descendants(matching: .any)
            .matching(identifier: "settings.applicationLanguage")
            .firstMatch
        XCTAssertTrue(applicationLanguagePicker.waitForExistence(timeout: 5))
        applicationLanguagePicker.tap()
        let dutchLanguage = app.descendants(matching: .any)
            .matching(identifier: "settings.applicationLanguage.nl")
            .firstMatch
        XCTAssertTrue(dutchLanguage.waitForExistence(timeout: 5))
        dutchLanguage.tap()
        XCTAssertTrue(tabBar.buttons["Kalender"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Taal"].waitForExistence(timeout: 5))

        let accountTabInDutch = tabBar.buttons["Account"]
        XCTAssertTrue(accountTabInDutch.waitForExistence(timeout: 5))
        accountTabInDutch.tap()
        XCTAssertTrue(app.staticTexts["Sessie"].waitForExistence(timeout: 5))
        let settingsTabInDutch = tabBar.buttons["Instellingen"]
        XCTAssertTrue(settingsTabInDutch.waitForExistence(timeout: 5))
        settingsTabInDutch.tap()

        applicationLanguagePicker.tap()
        let systemLanguage = app.descendants(matching: .any)
            .matching(identifier: "settings.applicationLanguage.system")
            .firstMatch
        XCTAssertTrue(systemLanguage.waitForExistence(timeout: 5))
        systemLanguage.tap()
        XCTAssertTrue(tabBar.buttons["Calendar"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))

        let accountTab = tabBar.buttons["Account"]
        XCTAssertTrue(accountTab.waitForExistence(timeout: 5))
        accountTab.tap()
        XCTAssertTrue(app.navigationBars["Account"].waitForExistence(timeout: 10))
        attachScreenshot(named: "HANSplanner Account screen")
    }

    private func attachScreenshot(named name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
