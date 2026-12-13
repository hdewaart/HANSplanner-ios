import CryptoKit
import XCTest

final class LoginScreenTests: XCTestCase {
    func testTOTPCodeMatchesRFC6238SHA1Vector() throws {
        let secret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
        let code = try generateTOTPCode(secret: secret, date: Date(timeIntervalSince1970: 59))

        XCTAssertEqual(code, "287082")
    }

    func testLoginScreenLaunchesInSimulator() {
        let app = XCUIApplication()
        app.launchArguments = appLaunchArguments + ["--uitesting-show-login"]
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

    func testDemoLoginSwitchesToWeekAndMonthViews() throws {
        let app = try signInToDemoCalendar()
        let timelineGrid = app.scrollViews["calendar.timeline.grid"]
        for period in ["week", "month"] {
            let periodButton = app.buttons["calendar.period.\(period)"]
            guard periodButton.waitForExistence(timeout: 5) else {
                XCTFail("The calendar should show the \(period.capitalized) view option.")
                return
            }
            guard periodButton.isHittable else {
                XCTFail("The \(period.capitalized) view option should be tappable.")
                return
            }
            periodButton.tap()

            let selectedPeriod = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "isSelected == true"),
                object: periodButton
            )
            XCTAssertEqual(
                XCTWaiter.wait(for: [selectedPeriod], timeout: 10),
                .completed,
                "The calendar should switch to \(period.capitalized) view."
            )
            XCTAssertTrue(timelineGrid.waitForExistence(timeout: 10))
            attachScreenshot(named: "HANSplanner Calendar \(period.capitalized) view")
        }

        let todayButton = app.buttons["calendar.today"]
        XCTAssertTrue(todayButton.waitForExistence(timeout: 5))
        XCTAssertTrue(todayButton.isHittable)
        todayButton.tap()
        XCTAssertTrue(app.buttons["calendar.period.month"].isSelected)
        XCTAssertTrue(timelineGrid.waitForExistence(timeout: 10))
    }

    func testDemoCalendarZoomButtonsAdjustAndResetTimelineScale() throws {
        let app = try signInToDemoCalendar()
        let dayButton = app.buttons["calendar.period.day"]
        XCTAssertTrue(dayButton.waitForExistence(timeout: 5))
        dayButton.tap()

        let hour8 = app.staticTexts["calendar.timeline.hour.8"]
        let hour9 = app.staticTexts["calendar.timeline.hour.9"]
        XCTAssertTrue(hour9.waitForExistence(timeout: 5))
        let zoomOut = app.buttons["calendar.zoomOut"]
        let zoomReset = app.buttons["calendar.zoomReset"]
        let zoomIn = app.buttons["calendar.zoomIn"]
        try revealCalendarZoomControls(in: app)
        XCTAssertTrue(zoomOut.waitForExistence(timeout: 5))
        XCTAssertTrue(zoomReset.waitForExistence(timeout: 5))
        XCTAssertTrue(zoomIn.waitForExistence(timeout: 5))
        XCTAssertEqual(
            app.buttons["calendar.period.month"].frame.midY,
            zoomOut.frame.midY,
            accuracy: 2,
            "The period selector and zoom controls should share one row."
        )
        XCTAssertFalse(zoomReset.isEnabled)

        zoomOut.tap()
        XCTAssertTrue(
            waitForHourSpacing(96, between: hour8, and: hour9),
            "Zooming out should produce 96-point hour spacing; measured \(hour9.frame.midX - hour8.frame.midX)."
        )
        XCTAssertTrue(zoomReset.isEnabled)

        zoomIn.tap()
        XCTAssertTrue(
            waitForHourSpacing(120, between: hour8, and: hour9),
            "Returning to default zoom should produce 120-point hour spacing; measured \(hour9.frame.midX - hour8.frame.midX)."
        )
        XCTAssertFalse(zoomReset.isEnabled)

        for _ in 0..<4 {
            zoomIn.tap()
        }
        XCTAssertTrue(
            waitForHourSpacing(216, between: hour8, and: hour9),
            "Maximum zoom should produce 216-point hour spacing; measured \(hour9.frame.midX - hour8.frame.midX)."
        )
        XCTAssertFalse(zoomIn.isEnabled)

        zoomReset.tap()
        XCTAssertTrue(
            waitForHourSpacing(120, between: hour8, and: hour9),
            "Reset zoom should produce 120-point hour spacing; measured \(hour9.frame.midX - hour8.frame.midX)."
        )
        XCTAssertFalse(zoomReset.isEnabled)

        zoomOut.tap()
        zoomOut.tap()
        XCTAssertTrue(
            waitForHourSpacing(72, between: hour8, and: hour9),
            "Minimum zoom should produce 72-point hour spacing; measured \(hour9.frame.midX - hour8.frame.midX)."
        )
        XCTAssertFalse(zoomOut.isEnabled)
    }

    func testCalendarSearchFindsProject100() throws {
        let app = try signInToDemoCalendar()
        let monthButton = app.buttons["calendar.period.month"]
        XCTAssertTrue(monthButton.waitForExistence(timeout: 5))
        monthButton.tap()

        let searchToggle = app.buttons["calendar.search.toggle"]
        XCTAssertTrue(searchToggle.waitForExistence(timeout: 5))
        searchToggle.tap()
        let searchField = app.textFields["calendar.search.field"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("100")
        let keyboardSearchButton = app.keyboards.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "search")
        ).firstMatch
        guard keyboardSearchButton.waitForExistence(timeout: 5) else {
            XCTFail("The keyboard should show a Search button.")
            return
        }
        keyboardSearchButton.tap()
        let keyboardDismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in !app.keyboards.firstMatch.exists },
            object: nil
        )
        guard XCTWaiter.wait(for: [keyboardDismissed], timeout: 5) == .completed else {
            XCTFail("Submitting the project search should dismiss the keyboard.")
            return
        }
        XCTAssertEqual(searchField.value as? String, "100")

        let timeline = app.scrollViews["calendar.timeline.grid"]
        guard timeline.waitForExistence(timeout: 10) else {
            XCTFail("No calendar timeline after searching for project 100.")
            return
        }
        let searchResult = app.buttons.matching(
            NSPredicate(format: "value == %@", "Search result")
        ).firstMatch
        let searchResultVisible = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in searchResult.exists && searchResult.isHittable },
            object: nil
        )
        guard XCTWaiter.wait(for: [searchResultVisible], timeout: 30) == .completed else {
            XCTFail("Searching for project 100 should jump to and reveal its booking.")
            return
        }
        searchResult.tap()

        let editSchedule = app.buttons["calendar.event.editSchedule"]
        XCTAssertTrue(editSchedule.waitForExistence(timeout: 5))
        XCTAssertFalse(
            searchResult.exists,
            "The booking event should be replaced by its detail screen after tapping."
        )
        XCTAssertTrue(app.staticTexts["Project number"].exists)
        XCTAssertTrue(app.staticTexts["100"].exists)

        editSchedule.tap()
        let saveSchedule = app.buttons["calendar.event.saveSchedule"]
        XCTAssertTrue(saveSchedule.waitForExistence(timeout: 5))
        attachScreenshot(named: "HANSplanner Booking schedule editor")
        saveSchedule.tap()

        let protectedBookingMessage = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "protected")
        ).firstMatch
        let saveCompleted = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                !saveSchedule.exists ||
                    app.alerts.firstMatch.exists ||
                    protectedBookingMessage.exists
            },
            object: nil
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [saveCompleted], timeout: 15),
            .completed,
            "Saving the booking schedule should complete or show the protected-booking response."
        )
        attachScreenshot(named: "HANSplanner Booking save result")
    }

    private func revealCalendarZoomControls(in app: XCUIApplication) throws {
        let controlsIdentifier = "calendar.controls"
        _ = try XCTUnwrap(
            app.scrollViews[controlsIdentifier].waitForExistence(timeout: 5)
                ? app.scrollViews[controlsIdentifier]
                : nil,
            "The calendar controls row should exist."
        )
        let zoomButtonIdentifiers = [
            "calendar.zoomOut",
            "calendar.zoomReset",
            "calendar.zoomIn"
        ]
        func zoomButtonsAreVisible() -> Bool {
            let viewport = app.scrollViews[controlsIdentifier].frame
            return zoomButtonIdentifiers.allSatisfy { identifier in
                let button = app.buttons[identifier]
                let frame = button.frame
                return button.exists && !frame.isEmpty && viewport.contains(frame)
            }
        }

        for _ in 0..<5 {
            if zoomButtonsAreVisible() { return }
            let controls = app.scrollViews[controlsIdentifier]
            let monthButton = app.buttons["calendar.period.month"]
            let rowY = (monthButton.frame.midY - controls.frame.minY) / controls.frame.height
            let trailingPoint = controls.coordinate(
                withNormalizedOffset: CGVector(dx: 0.98, dy: rowY)
            )
            let leadingPoint = controls.coordinate(
                withNormalizedOffset: CGVector(dx: 0.2, dy: rowY)
            )
            trailingPoint.press(forDuration: 0.05, thenDragTo: leadingPoint)
        }
        _ = try XCTUnwrap(
            zoomButtonsAreVisible() ? app.scrollViews[controlsIdentifier] : nil,
            "The zoom buttons should be visible after scrolling the calendar controls row."
        )
    }

    private func signInToDemoCalendar() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = appLaunchArguments + ["-defaultCalendarStartMinutes", "480"]
        app.launch()
        let calendarToday = app.buttons["calendar.today"]
        if calendarToday.waitForExistence(timeout: 5) {
            return app
        }

        let environment = ProcessInfo.processInfo.environment
        guard
            let email = environment["HANSPLANNER_DEMO_EMAIL"], !email.isEmpty,
            let password = environment["HANSPLANNER_DEMO_PASSWORD"], !password.isEmpty
        else {
            throw XCTSkip("Configure HANSPLANNER_DEMO_EMAIL and HANSPLANNER_DEMO_PASSWORD secrets to run the demo login.")
        }

        let emailField = app.textFields["login.email"]
        let passwordField = app.secureTextFields["login.password"]
        let signInButton = app.buttons["login.signIn"]

        try XCTUnwrap(emailField.waitForExistence(timeout: 5) ? emailField : nil, "The login form should open.")
        emailField.tap()
        emailField.typeText(email)
        passwordField.tap()
        if !waitForKeyboardFocus(passwordField, timeout: 2) {
            passwordField.tap()
        }
        guard waitForKeyboardFocus(passwordField, timeout: 5) else {
            attachScreenshot(named: "HANSplanner demo password focus failed")
            return try XCTUnwrap(
                nil,
                "The password field should have keyboard focus before entering the demo password."
            )
        }
        passwordField.typeText(password)
        signInButton.tap()

        let verificationCodeField = app.secureTextFields["login.verificationCode"]
        let loginError = app.staticTexts["login.error"]
        let loginResponse = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                calendarToday.exists || verificationCodeField.exists || loginError.exists
            },
            object: nil
        )
        guard XCTWaiter.wait(for: [loginResponse], timeout: 35) == .completed else {
            attachScreenshot(named: "HANSplanner demo login response timeout")
            return try XCTUnwrap(
                nil,
                "Neither the calendar nor a login response appeared within 35 seconds after signing in."
            )
        }
        if verificationCodeField.exists {
            guard
                let secret = environment[twoFactorSecretEnvironmentVariable],
                !secret.isEmpty
            else {
                throw XCTSkip(
                    "Configure \(twoFactorSecretEnvironmentVariable) to test this account's two-factor login."
                )
            }
            let code = try generateTOTPCode(secret: secret)
            verificationCodeField.tap()
            verificationCodeField.typeText(code)
            signInButton.tap()
        }

        let loginFinished = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                calendarToday.exists || loginError.exists
            },
            object: nil
        )
        let loginFinishedInTime = XCTWaiter.wait(for: [loginFinished], timeout: 40) == .completed
        guard loginFinishedInTime, calendarToday.exists else {
            let message = loginError.exists
                ? loginError.label
                : "Login did not finish before the request timeout."
            attachScreenshot(named: "HANSplanner demo login failure")
            return try XCTUnwrap(nil, "Demo login failed: \(message)")
        }
        dismissPasswordSavePrompt(in: app)
        return app
    }

    private var appLaunchArguments: [String] {
        var arguments = ["-rememberSession", "YES", "-biometricUnlockEnabled", "NO"]
        if useRelease {
            arguments.append("--release")
        }
        return arguments
    }

    private var useRelease: Bool {
        ProcessInfo.processInfo.environment["HANSPLANNER_USE_RELEASE"] == "true"
    }

    private var twoFactorSecretEnvironmentVariable: String {
        useRelease ? "HANSPLANNER_RELEASE_DEMO_2FA_SECRET" : "HANSPLANNER_DEMO_2FA_SECRET"
    }

    private func waitForHourSpacing(
        _ expected: CGFloat,
        between firstHour: XCUIElement,
        and secondHour: XCUIElement,
        accuracy: CGFloat = 2
    ) -> Bool {
        // Snapshots can take many seconds on CI, so always check once more after the deadline.
        let deadline = Date().addingTimeInterval(60)
        var timedOut = false
        repeat {
            timedOut = Date() >= deadline
            if firstHour.exists, secondHour.exists,
               abs(secondHour.frame.midX - firstHour.frame.midX - expected) <= accuracy {
                return true
            }
            Thread.sleep(forTimeInterval: 0.5)
        } while !timedOut
        return false
    }

    private func waitForKeyboardFocus(_ field: XCUIElement, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hasKeyboardFocus == true"),
            object: field
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func isAtDayStart(_ hourLabel: XCUIElement, in timelineGrid: XCUIElement) -> Bool {
        hourLabel.exists && abs(hourLabel.frame.midX - timelineGrid.frame.minX - 12) <= 10
    }

    func testDemoLoginOpensCalendarWhenSecretsAreConfigured() throws {
        let app = try signInToDemoCalendar()
        let calendarToday = app.buttons["calendar.today"]
        attachScreenshot(named: "HANSplanner Calendar screen")

        for period in ["day", "week", "month"] {
            let periodButton = app.buttons["calendar.period.\(period)"]
            guard periodButton.waitForExistence(timeout: 5) else {
                XCTFail("Calendar \(period) period button should exist.")
                return
            }
            guard periodButton.isHittable else {
                attachScreenshot(named: "HANSplanner Calendar \(period.capitalized) button blocked")
                XCTFail("Calendar \(period) period button should be hittable before tapping.")
                return
            }
            periodButton.tap()
            if period == "day" {
                let timelineGrid = app.scrollViews["calendar.timeline.grid"]
                XCTAssertTrue(timelineGrid.waitForExistence(timeout: 5))
                let hourLabel = app.staticTexts["calendar.timeline.hour.8"]
                let nextHourLabel = app.staticTexts["calendar.timeline.hour.9"]
                let quarterLabel = app.staticTexts["calendar.timeline.minute.8.15"]
                let isAtStartTime = NSPredicate { _, _ in
                    self.isAtDayStart(hourLabel, in: timelineGrid)
                }
                let startTime = XCTNSPredicateExpectation(predicate: isAtStartTime, object: nil)
                guard XCTWaiter.wait(for: [startTime], timeout: 15) == .completed else {
                    attachScreenshot(named: "HANSplanner Calendar Day start time")
                    XCTFail("The configured 08:00 tick should appear near the left edge.")
                    return
                }
                XCTAssertEqual(hourLabel.label, "08")
                XCTAssertTrue(quarterLabel.exists)
                XCTAssertEqual(quarterLabel.frame.midX - hourLabel.frame.midX, 30, accuracy: 2)
                XCTAssertTrue(nextHourLabel.exists)
                XCTAssertEqual(nextHourLabel.frame.midX - hourLabel.frame.midX, 120, accuracy: 2)

                // Pause before lifting so the test measures the drag rather than a fling.
                let headerCenter = timelineGrid.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
                    .withOffset(CGVector(dx: 0, dy: 12))
                func dragTimeline(by distance: CGFloat) {
                    headerCenter.press(
                        forDuration: 0.1,
                        thenDragTo: headerCenter.withOffset(CGVector(dx: distance, dy: 0)),
                        withVelocity: .slow,
                        thenHoldForDuration: 0.3
                    )
                }

                func waitForTimelineMovement(direction: CGFloat, from initialX: CGFloat) -> Bool {
                    let movement = XCTNSPredicateExpectation(
                        predicate: NSPredicate { _, _ in
                            guard nextHourLabel.exists else { return false }
                            let x = nextHourLabel.frame.midX
                            return direction * (x - initialX) > 20
                        },
                        object: nil
                    )
                    return XCTWaiter.wait(for: [movement], timeout: 15) == .completed
                }

                let initialX = nextHourLabel.frame.midX
                dragTimeline(by: -80)
                guard waitForTimelineMovement(direction: -1, from: initialX) else {
                    attachScreenshot(named: "HANSplanner Calendar Day left swipe failed")
                    XCTFail("Swiping left should move the Day timeline toward later hours.")
                    return
                }
                attachScreenshot(named: "HANSplanner Calendar Day swiped left")

                calendarToday.tap()
                let resetTime = XCTNSPredicateExpectation(predicate: isAtStartTime, object: nil)
                guard XCTWaiter.wait(for: [resetTime], timeout: 15) == .completed else {
                    attachScreenshot(named: "HANSplanner Calendar Day after tapping Today")
                    XCTFail("Today should reset the Day timeline to the configured start time.")
                    return
                }

                dragTimeline(by: 80)
                guard waitForTimelineMovement(direction: 1, from: initialX) else {
                    attachScreenshot(named: "HANSplanner Calendar Day right swipe failed")
                    XCTFail("Swiping right should move the Day timeline toward earlier hours.")
                    return
                }
                attachScreenshot(named: "HANSplanner Calendar Day swiped right")
            }
            attachScreenshot(named: "HANSplanner Calendar \(period.capitalized) view")
        }

        let createEventButton = app.buttons["calendar.createEvent"]
        guard createEventButton.waitForExistence(timeout: 5) else {
            XCTFail("The Create event button should be available.")
            return
        }
        let createEventEnabled = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isEnabled == true"),
            object: createEventButton
        )
        guard XCTWaiter.wait(for: [createEventEnabled], timeout: 60) == .completed else {
            attachScreenshot(named: "HANSplanner Create event button unavailable")
            XCTFail("The Create event button should become enabled after resources load.")
            return
        }

        func openCreateEventMenu() {
            createEventButton.coordinate(
                withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
            ).tap()
        }

        openCreateEventMenu()
        let employeeEventButton = app.buttons["calendar.createEmployee"]
        guard employeeEventButton.waitForExistence(timeout: 5) else {
            attachScreenshot(named: "HANSplanner Create event menu missing")
            XCTFail("The Create event menu should contain the Employee event option.")
            return
        }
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
            openCreateEventMenu()
            let eventTypeButton = app.buttons[identifier]
            guard eventTypeButton.waitForExistence(timeout: 5) else {
                attachScreenshot(named: "HANSplanner Create event menu missing")
                XCTFail("The Create event menu should contain \(title).")
                return
            }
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

    private func dismissPasswordSavePrompt(in app: XCUIApplication) {
        let dismissButton = app.buttons.matching(
            NSPredicate(format: "label == %@", "Not Now")
        ).firstMatch
        guard dismissButton.waitForExistence(timeout: 5) else { return }

        dismissButton.tap()
        let promptDismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: dismissButton
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [promptDismissed], timeout: 5),
            .completed,
            "The Save Password prompt should be dismissed before calendar interaction."
        )
    }

    private func generateTOTPCode(secret: String, date: Date = Date()) throws -> String {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        var secretBytes: [UInt8] = []
        var buffer: UInt32 = 0
        var bitCount = 0

        for character in secret.uppercased() where character != "=" && !character.isWhitespace {
            guard let value = alphabet.firstIndex(of: character) else {
                throw TOTPError.invalidSecret
            }
            buffer = (buffer << 5) | UInt32(value)
            bitCount += 5
            if bitCount >= 8 {
                bitCount -= 8
                secretBytes.append(UInt8((buffer >> bitCount) & 0xff))
                buffer &= (1 << bitCount) - 1
            }
        }

        guard !secretBytes.isEmpty else {
            throw TOTPError.invalidSecret
        }

        let counter = UInt64(date.timeIntervalSince1970 / 30)
        var message = [UInt8](repeating: 0, count: 8)
        for index in 0..<message.count {
            message[message.count - index - 1] = UInt8((counter >> (index * 8)) & 0xff)
        }

        let key = SymmetricKey(data: Data(secretBytes))
        let digest = Array(HMAC<Insecure.SHA1>.authenticationCode(for: Data(message), using: key))
        let offset = Int(digest[digest.count - 1] & 0x0f)
        let truncatedCode = (UInt32(digest[offset] & 0x7f) << 24)
            | (UInt32(digest[offset + 1]) << 16)
            | (UInt32(digest[offset + 2]) << 8)
            | UInt32(digest[offset + 3])
        return String(format: "%06u", truncatedCode % 1_000_000)
    }

    private enum TOTPError: Error {
        case invalidSecret
    }
}
