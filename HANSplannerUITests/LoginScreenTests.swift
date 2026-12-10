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

    func testDemoLoginOpensDayView() throws {
        let app = try signInToDemoCalendar()
        let dayButton = app.buttons["calendar.period.day"]
        let hittable = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isHittable == true"),
            object: dayButton
        )
        guard XCTWaiter.wait(for: [hittable], timeout: 5) == .completed else {
            attachScreenshot(named: "HANSplanner Calendar Day button unavailable")
            XCTFail("The Day button was not available.")
            return
        }
        dayButton.tap()
        let timelineGrid = app.scrollViews["calendar.timeline.grid"]
        let hourLabel = app.staticTexts["calendar.timeline.hour.8"]
        let dayOpened = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                dayButton.isSelected && timelineGrid.exists
                    && self.isAtDayStart(hourLabel, in: timelineGrid)
            },
            object: nil
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [dayOpened], timeout: 15),
            .completed,
            "Day view should open at 08:00."
        )
        attachScreenshot(named: "HANSplanner Calendar Day view")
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
        XCTAssertTrue(waitForHourSpacing(96, between: hour8, and: hour9))
        XCTAssertTrue(zoomReset.isEnabled)

        zoomIn.tap()
        XCTAssertTrue(waitForHourSpacing(120, between: hour8, and: hour9))
        XCTAssertFalse(zoomReset.isEnabled)

        for _ in 0..<4 {
            zoomIn.tap()
        }
        XCTAssertTrue(waitForHourSpacing(216, between: hour8, and: hour9))
        XCTAssertFalse(zoomIn.isEnabled)

        zoomReset.tap()
        XCTAssertTrue(waitForHourSpacing(120, between: hour8, and: hour9))
        XCTAssertFalse(zoomReset.isEnabled)

        zoomOut.tap()
        zoomOut.tap()
        XCTAssertTrue(waitForHourSpacing(72, between: hour8, and: hour9))
        XCTAssertFalse(zoomOut.isEnabled)
    }

    func testOptInEditsAndSavesRoomBooking150() throws {
        guard ProcessInfo.processInfo.environment["HANSPLANNER_ALLOW_BOOKING_SAVE_TEST"] == "1" else {
            throw XCTSkip("Set HANSPLANNER_ALLOW_BOOKING_SAVE_TEST=1 to update demo booking B#150.")
        }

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
        searchField.typeText("150\n")
        let keyboardDismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in !app.keyboards.firstMatch.exists },
            object: nil
        )
        guard XCTWaiter.wait(for: [keyboardDismissed], timeout: 5) == .completed else {
            XCTFail("Submitting the booking search should dismiss the keyboard.")
            return
        }
        XCTAssertEqual(searchField.value as? String, "150")

        let timeline = app.scrollViews["calendar.timeline.grid"]
        guard timeline.waitForExistence(timeout: 10) else {
            XCTFail("No calendar timeline after searching for 150 in the selected month.")
            return
        }
        let bookings = app.buttons.matching(identifier: "calendar.event.booking.150")
        func hittableBooking() -> XCUIElement? {
            let timelineFrame = timeline.frame
            let chartFrame = CGRect(
                x: timelineFrame.minX + 140,
                y: timelineFrame.minY,
                width: max(0, timelineFrame.width - 140),
                height: timelineFrame.height
            )
            return bookings.allElementsBoundByIndex.first {
                let frame = $0.frame
                return !frame.isEmpty
                    && chartFrame.contains(frame)
                    && $0.isHittable
            }
        }

        let headerLeft = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0))
            .withOffset(CGVector(dx: 0, dy: 20))
        let headerRight = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0))
            .withOffset(CGVector(dx: 0, dy: 20))
        var booking = hittableBooking()
        for _ in 0..<30 where booking == nil {
            headerRight.press(forDuration: 0.1, thenDragTo: headerLeft)
            booking = hittableBooking()
        }
        for _ in 0..<30 where booking == nil {
            headerLeft.press(forDuration: 0.1, thenDragTo: headerRight)
            booking = hittableBooking()
        }
        let visibleBooking = try XCTUnwrap(
            booking,
            "Could not scroll B#150 fully into the visible timeline, clear of the fixed resource column."
        )
        visibleBooking.tap()

        let bookingReference = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "B#150")
        ).firstMatch
        XCTAssertTrue(bookingReference.waitForExistence(timeout: 5))

        let editSchedule = app.buttons["calendar.event.editSchedule"]
        XCTAssertTrue(editSchedule.waitForExistence(timeout: 5))
        editSchedule.tap()

        let save = app.buttons["calendar.event.saveSchedule"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        save.tap()

        let editor = app.navigationBars["Edit schedule"]
        let editorDismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: editor
        )
        XCTAssertEqual(XCTWaiter.wait(for: [editorDismissed], timeout: 30), .completed)
        XCTAssertTrue(editSchedule.waitForExistence(timeout: 5))
        XCTAssertTrue(bookingReference.exists)
    }

    private func revealCalendarZoomControls(in app: XCUIApplication) throws {
        let controls = app.scrollViews["calendar.controls"]
        _ = try XCTUnwrap(controls.waitForExistence(timeout: 5) ? controls : nil, "The calendar controls row should exist.")
        let zoomButtons = ["calendar.zoomOut", "calendar.zoomReset", "calendar.zoomIn"].map {
            app.buttons[$0]
        }
        func zoomButtonsAreVisible() -> Bool {
            let viewport = controls.frame
            return zoomButtons.allSatisfy { button in
                guard button.exists else { return false }
                let frame = button.frame
                return !frame.isEmpty && viewport.contains(frame)
            }
        }

        let trailingPoint = controls.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
        let leadingPoint = controls.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        for _ in 0..<3 {
            if zoomButtonsAreVisible() { return }
            trailingPoint.press(forDuration: 0.1, thenDragTo: leadingPoint)
        }
        _ = try XCTUnwrap(
            zoomButtonsAreVisible() ? controls : nil,
            "The zoom buttons should be visible after scrolling the calendar controls row."
        )
    }

    private func signInToDemoCalendar() throws -> XCUIApplication {
        let environment = ProcessInfo.processInfo.environment
        guard
            let email = environment["HANSPLANNER_DEMO_EMAIL"], !email.isEmpty,
            let password = environment["HANSPLANNER_DEMO_PASSWORD"], !password.isEmpty
        else {
            throw XCTSkip("Configure HANSPLANNER_DEMO_EMAIL and HANSPLANNER_DEMO_PASSWORD secrets to run the demo login.")
        }

        let app = XCUIApplication()
        app.launchArguments = ["--uitesting-reset-session", "-defaultCalendarStartMinutes", "480"]
        app.launch()
        let emailField = app.textFields["login.email"]
        let passwordField = app.secureTextFields["login.password"]
        let signInButton = app.buttons["login.signIn"]

        try XCTUnwrap(emailField.waitForExistence(timeout: 5) ? emailField : nil, "The login form should open.")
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
            return try XCTUnwrap(nil, "Demo login failed: \(message)")
        }
        dismissPasswordSavePrompt(in: app)
        return app
    }

    private func waitForHourSpacing(
        _ expected: CGFloat,
        between firstHour: XCUIElement,
        and secondHour: XCUIElement,
        accuracy: CGFloat = 2
    ) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                firstHour.exists
                    && secondHour.exists
                    && abs(secondHour.frame.midX - firstHour.frame.midX - expected) <= accuracy
            },
            object: nil
        )
        return XCTWaiter.wait(for: [expectation], timeout: 5) == .completed
    }

    private func isAtDayStart(_ hourLabel: XCUIElement, in timelineGrid: XCUIElement) -> Bool {
        hourLabel.exists && abs(hourLabel.frame.midX - timelineGrid.frame.minX - 12) < 2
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
            let hittableExpectation = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "isHittable == true"),
                object: periodButton
            )
            guard XCTWaiter.wait(for: [hittableExpectation], timeout: 5) == .completed else {
                attachScreenshot(named: "HANSplanner Calendar \(period.capitalized) button blocked")
                XCTFail("Calendar \(period) period button should be hittable before tapping.")
                return
            }
            periodButton.tap()
            let selectionExpectation = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "isSelected == true"),
                object: periodButton
            )
            guard XCTWaiter.wait(for: [selectionExpectation], timeout: 5) == .completed else {
                XCTFail("Calendar \(period) period button should become selected after tapping.")
                return
            }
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
                guard XCTWaiter.wait(for: [startTime], timeout: 5) == .completed else {
                    attachScreenshot(named: "HANSplanner Calendar Day start time")
                    XCTFail("The configured 08:00 tick should open 12 points from the left edge.")
                    return
                }
                XCTAssertEqual(hourLabel.label, "08")
                XCTAssertTrue(quarterLabel.exists)
                XCTAssertEqual(quarterLabel.frame.midX - hourLabel.frame.midX, 30, accuracy: 2)
                XCTAssertTrue(nextHourLabel.exists)
                XCTAssertEqual(nextHourLabel.frame.midX - hourLabel.frame.midX, 120, accuracy: 2)
                let scrollProbe = app.staticTexts["calendar.timeline.hour.10"]
                XCTAssertTrue(scrollProbe.exists)
                let initialX = scrollProbe.frame.midX

                // Swipe on the header so the gesture does not start on a draggable event.
                let leftSwipeStart = timelineGrid.coordinate(
                    withNormalizedOffset: CGVector(dx: 0.8, dy: 0.03)
                )
                let leftSwipeEnd = timelineGrid.coordinate(
                    withNormalizedOffset: CGVector(dx: 0.4, dy: 0.03)
                )
                leftSwipeStart.press(forDuration: 0.1, thenDragTo: leftSwipeEnd)
                let movedLeftExpectation = XCTNSPredicateExpectation(
                    predicate: NSPredicate { _, _ in
                        scrollProbe.frame.midX < initialX - 20
                    },
                    object: nil
                )
                guard XCTWaiter.wait(for: [movedLeftExpectation], timeout: 5) == .completed else {
                    attachScreenshot(named: "HANSplanner Calendar Day left swipe failed")
                    XCTFail("Swiping left should move the Day timeline toward later hours.")
                    return
                }
                attachScreenshot(named: "HANSplanner Calendar Day swiped left")

                calendarToday.tap()
                let resetTime = XCTNSPredicateExpectation(predicate: isAtStartTime, object: nil)
                guard XCTWaiter.wait(for: [resetTime], timeout: 5) == .completed else {
                    attachScreenshot(named: "HANSplanner Calendar Day after tapping Today")
                    XCTFail("Today should reset the Day timeline to the configured start time.")
                    return
                }

                let rightSwipeStart = timelineGrid.coordinate(
                    withNormalizedOffset: CGVector(dx: 0.4, dy: 0.03)
                )
                let rightSwipeEnd = timelineGrid.coordinate(
                    withNormalizedOffset: CGVector(dx: 0.6, dy: 0.03)
                )
                rightSwipeStart.press(forDuration: 0.1, thenDragTo: rightSwipeEnd)
                let movedRightExpectation = XCTNSPredicateExpectation(
                    predicate: NSPredicate { _, _ in
                        hourLabel.frame.midX > timelineGrid.frame.minX + 32
                    },
                    object: nil
                )
                guard XCTWaiter.wait(for: [movedRightExpectation], timeout: 5) == .completed else {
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
        guard XCTWaiter.wait(for: [createEventEnabled], timeout: 10) == .completed else {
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
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let systemDismissButton = springboard.buttons["Not Now"]
        if systemDismissButton.waitForExistence(timeout: 5) {
            systemDismissButton.tap()
            return
        }

        let alertDismissButton = app.alerts.buttons["Not Now"]
        if alertDismissButton.exists {
            alertDismissButton.tap()
            return
        }

        let appDismissButton = app.buttons["Not Now"]
        if appDismissButton.exists {
            appDismissButton.tap()
        }
    }
}
