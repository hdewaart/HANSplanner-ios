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
        XCTAssertTrue(app.buttons["login.passkey"].isHittable)
        XCTAssertTrue(app.buttons["login.google"].isHittable)
        XCTAssertTrue(app.buttons["login.microsoft"].isHittable)
        XCTAssertTrue(passwordField.isHittable)
        XCTAssertTrue(signInButton.isHittable)
        attachScreenshot(named: "HANSplanner login screen")
    }

    func testCalendarSearchFindsConfiguredProject() throws {
        let projectNumber = useRelease ? "100" : "150"
        let app = try signInToDemoCalendar()
        let monthButton = app.buttons["calendar.period.month"]
        XCTAssertTrue(monthButton.waitForExistence(timeout: 5))
        monthButton.tap()
        let monthSelected = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isSelected == true"),
            object: monthButton
        )
        guard XCTWaiter.wait(for: [monthSelected], timeout: 10) == .completed else {
            XCTFail("The calendar should switch to Month before searching.")
            return
        }
        let createEventButton = app.buttons["calendar.createEvent"]
        guard createEventButton.waitForExistence(timeout: 5) else {
            XCTFail("The Create event button should be available before searching.")
            return
        }
        let calendarLoaded = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isEnabled == true"),
            object: createEventButton
        )
        guard XCTWaiter.wait(for: [calendarLoaded], timeout: 60) == .completed else {
            attachScreenshot(named: "HANSplanner Calendar load before project search")
            XCTFail("The calendar should finish loading before searching for a project.")
            return
        }

        guard scrollCalendarControlsToRight(in: app) else {
            attachScreenshot(named: "HANSplanner Calendar controls could not scroll")
            XCTFail("The calendar toolbar should scroll to reveal its search control.")
            return
        }
        let searchToggle = app.buttons["calendar.search.toggle"]
        XCTAssertTrue(searchToggle.waitForExistence(timeout: 5))
        XCTAssertTrue(searchToggle.isHittable, "Search should be visible after scrolling the calendar controls.")
        searchToggle.tap()
        let searchField = app.textFields["calendar.search.field"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText(projectNumber)
        let keyboardSearchButton = app.keyboards.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "search")
        ).firstMatch
        guard keyboardSearchButton.waitForExistence(timeout: 5) else {
            XCTFail("The keyboard should show a Search button.")
            return
        }
        keyboardSearchButton.tap()
        XCTAssertEqual(searchField.value as? String, projectNumber)
        let dayButton = app.buttons["calendar.period.day"]
        let dayViewSelected = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in dayButton.isSelected },
            object: nil
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [dayViewSelected], timeout: 10),
            .completed,
            "Finding a calendar event should switch to day view."
        )

        let searchResult = app.buttons.matching(
            NSPredicate(format: "value == %@", "Search result")
        ).firstMatch
        let searchResultVisible = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in searchResult.exists && searchResult.isHittable },
            object: nil
        )
        guard XCTWaiter.wait(for: [searchResultVisible], timeout: 30) == .completed else {
            XCTFail("Searching for project \(projectNumber) should jump to and reveal its booking.")
            return
        }
        searchResult.tap()

        let selectedEvent = app.buttons.matching(
            NSPredicate(format: "value == %@", "Selected")
        ).firstMatch
        XCTAssertTrue(selectedEvent.waitForExistence(timeout: 5))
        selectedEvent.tap()

        let editSchedule = app.buttons["calendar.event.editSchedule"]
        XCTAssertTrue(editSchedule.waitForExistence(timeout: 5))
        XCTAssertFalse(
            selectedEvent.exists,
            "The booking event should be replaced by its detail screen after tapping."
        )
        XCTAssertTrue(app.buttons["calendar.navigationMenu"].exists)
        XCTAssertTrue(app.buttons["calendar.event.actions"].exists)
        XCTAssertTrue(app.staticTexts["Room details"].exists)
        XCTAssertTrue(app.staticTexts["Project number"].exists)
        XCTAssertTrue(app.staticTexts[projectNumber].exists)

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

    func testFileLibrarySearchesAndSavesMediaDetails() throws {
        let app = try signInToDemoCalendar()
        let fileLibraryTab = app.tabBars.buttons["tab.files"]
        XCTAssertTrue(fileLibraryTab.waitForExistence(timeout: 5))
        fileLibraryTab.tap()

        let loadedContent = app.descendants(matching: .any)["fileLibrary.content.loaded"]
        let loadError = app.descendants(matching: .any)["fileLibrary.loadError"]
        let libraryFinishedLoading = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in loadedContent.exists || loadError.exists },
            object: nil
        )
        guard XCTWaiter.wait(for: [libraryFinishedLoading], timeout: 90) == .completed else {
            attachScreenshot(named: "HANSplanner File Library loading timeout")
            XCTFail("The File Library should finish loading within 90 seconds.")
            return
        }
        guard !loadError.exists else {
            attachScreenshot(named: "HANSplanner File Library loading error")
            XCTFail("The File Library should load before searching.")
            return
        }
        let moreActionsMenu = app.descendants(matching: .any)["fileLibrary.moreActions"]
        XCTAssertTrue(moreActionsMenu.waitForExistence(timeout: 5))
        XCTAssertTrue(moreActionsMenu.isHittable)
        moreActionsMenu.tap()
        let recentlyDeletedAction = app.buttons["fileLibrary.recentlyDeleted.open"]
        XCTAssertTrue(recentlyDeletedAction.waitForExistence(timeout: 5))
        recentlyDeletedAction.tap()
        XCTAssertTrue(app.staticTexts["fileLibrary.recentlyDeleted.title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["fileLibrary.recentlyDeleted.refresh"].isHittable)
        let recentlyDeletedLoaded = app.staticTexts["fileLibrary.recentlyDeleted.loaded"]
        XCTAssertTrue(recentlyDeletedLoaded.waitForExistence(timeout: 90))
        XCTAssertFalse(
            app.staticTexts["fileLibrary.recentlyDeleted.loadError"].exists,
            "Recently Deleted should load successfully before capturing its screenshot."
        )
        attachScreenshot(named: "HANSplanner File Library Recently Deleted")
        let backButton = app.buttons["fileLibrary.recentlyDeleted.back"]
        XCTAssertTrue(backButton.isHittable)
        backButton.tap()
        attachScreenshot(named: "HANSplanner File Library before search")

        let firstFileTitle = app.staticTexts["fileLibrary.fileTitle"].firstMatch
        for _ in 0..<20 where !firstFileTitle.exists {
            app.swipeUp()
        }
        guard firstFileTitle.waitForExistence(timeout: 5) else {
            attachScreenshot(named: "HANSplanner File Library without searchable files")
            XCTFail("The File Library should contain a media file to search.")
            return
        }
        let searchTerm = firstFileTitle.label

        let searchField = app.textFields["fileLibrary.search"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 10))
        searchField.tap()
        searchField.typeText(searchTerm)
        XCTAssertEqual(searchField.value as? String, searchTerm)
        attachScreenshot(named: "HANSplanner File Library search entered")

        let keyboardReturnButton = app.keyboards.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "return")
        ).firstMatch
        if keyboardReturnButton.waitForExistence(timeout: 5) {
            keyboardReturnButton.tap()
        }

        let fileDetailsButton = app.descendants(matching: .any)
            .matching(identifier: "fileLibrary.fileDetails")
            .firstMatch
        for _ in 0..<10 where !fileDetailsButton.exists {
            loadedContent.swipeDown()
        }
        guard fileDetailsButton.waitForExistence(timeout: 60) else {
            attachScreenshot(named: "HANSplanner File Library search result missing")
            XCTFail("Searching for \(searchTerm) should reveal the media file.")
            return
        }
        for _ in 0..<4 where !fileDetailsButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(fileDetailsButton.isHittable, "The matching media file should be openable.")
        fileDetailsButton.tap()

        let editButton = app.descendants(matching: .any)
            .matching(identifier: "fileLibrary.editDetails")
            .firstMatch
        XCTAssertTrue(editButton.waitForExistence(timeout: 30))
        XCTAssertTrue(editButton.isHittable)
        let previewReady = app.descendants(matching: .any)["fileLibrary.preview.ready"]
        XCTAssertTrue(
            previewReady.waitForExistence(timeout: 90),
            "The file preview should finish loading before capturing the details screen."
        )
        attachScreenshot(named: "HANSplanner File Library media details")

        let versionsButton = app.buttons["Versions"]
        XCTAssertTrue(versionsButton.waitForExistence(timeout: 5))
        versionsButton.tap()
        let versionsPage = app.descendants(matching: .any)["fileLibrary.versions.title"]
        guard versionsPage.waitForExistence(timeout: 5) else {
            attachScreenshot(named: "HANSplanner File Library versions page missing")
            XCTFail("The Versions page should appear after tapping Versions.")
            return
        }
        let versionsLoaded = app.descendants(matching: .any)["fileLibrary.versions.loaded"]
        guard versionsLoaded.waitForExistence(timeout: 90) else {
            attachScreenshot(named: "HANSplanner File Library versions did not load")
            XCTFail("The Versions page should finish loading.")
            return
        }
        attachScreenshot(named: "HANSplanner File Library versions")
        let closeVersions = app.descendants(matching: .any)["fileLibrary.versions.close"]
        guard closeVersions.waitForExistence(timeout: 5) else {
            XCTFail("The Versions page should provide a Back button.")
            return
        }
        closeVersions.tap()

        let versionsDismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: versionsPage
        )
        guard XCTWaiter.wait(for: [versionsDismissed], timeout: 5) == .completed else {
            attachScreenshot(named: "HANSplanner File Library versions page did not close")
            XCTFail("The Versions page should close before opening Comments.")
            return
        }
        let commentsButton = app.buttons["Comments"]
        guard commentsButton.waitForExistence(timeout: 5) else {
            XCTFail("The Comments button should be available after closing Versions.")
            return
        }
        commentsButton.tap()
        let commentsPage = app.descendants(matching: .any)["fileLibrary.comments.title"]
        guard commentsPage.waitForExistence(timeout: 5) else {
            attachScreenshot(named: "HANSplanner File Library comments page missing")
            XCTFail("The Comments page should appear after tapping Comments.")
            return
        }
        let commentsLoaded = app.descendants(matching: .any)["fileLibrary.comments.loaded"]
        guard commentsLoaded.waitForExistence(timeout: 90) else {
            attachScreenshot(named: "HANSplanner File Library comments did not load")
            XCTFail("The Comments page should finish loading.")
            return
        }
        attachScreenshot(named: "HANSplanner File Library comments")
        let closeComments = app.descendants(matching: .any)["fileLibrary.comments.close"]
        guard closeComments.waitForExistence(timeout: 5) else {
            XCTFail("The Comments page should provide a Back button.")
            return
        }
        closeComments.tap()

        let commentsDismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: commentsPage
        )
        guard XCTWaiter.wait(for: [commentsDismissed], timeout: 5) == .completed else {
            attachScreenshot(named: "HANSplanner File Library comments page did not close")
            XCTFail("The Comments page should close before reopening the edit sheet.")
            return
        }
        let editButtonAfterComments = app.descendants(matching: .any)
            .matching(identifier: "fileLibrary.editDetails")
            .firstMatch
        guard editButtonAfterComments.waitForExistence(timeout: 5),
              editButtonAfterComments.isHittable
        else {
            XCTFail("The Edit button should be available after closing Comments.")
            return
        }
        editButtonAfterComments.tap()

        let saveButton = app.descendants(matching: .any)
            .matching(identifier: "fileLibrary.saveDetails")
            .firstMatch
        guard saveButton.waitForExistence(timeout: 30) else {
            attachScreenshot(named: "HANSplanner File Library edit sheet missing")
            XCTFail("The edit sheet should appear after tapping Edit.")
            return
        }
        attachScreenshot(named: "HANSplanner File Library edit media details")
        XCTAssertTrue(saveButton.isHittable)
        saveButton.tap()

        let editorDismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in !saveButton.exists },
            object: nil
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [editorDismissed], timeout: 60),
            .completed,
            "Saving media details should dismiss the edit sheet."
        )
        attachScreenshot(named: "HANSplanner File Library after save media details")
    }

    private func scrollCalendarControlsToRight(in app: XCUIApplication) -> Bool {
        let calendarControls = app.scrollViews["calendar.controls"]
        guard calendarControls.waitForExistence(timeout: 5) else { return false }
        let todayButton = app.buttons["calendar.today"]
        guard todayButton.waitForExistence(timeout: 5) else { return false }
        let rightmostControl = app.buttons["calendar.refresh"]
        guard rightmostControl.waitForExistence(timeout: 5) else { return false }
        let rowY = (todayButton.frame.midY - calendarControls.frame.minY)
            / calendarControls.frame.height
        for _ in 0..<5 {
            let refreshFrame = rightmostControl.frame
            if calendarControls.frame.contains(
                CGPoint(x: refreshFrame.midX, y: refreshFrame.midY)
            ) {
                return true
            }
            let dragStart = calendarControls.coordinate(
                withNormalizedOffset: CGVector(dx: 0.9, dy: rowY)
            )
            let dragEnd = calendarControls.coordinate(
                withNormalizedOffset: CGVector(dx: 0.1, dy: rowY)
            )
            dragStart.press(forDuration: 0.1, thenDragTo: dragEnd)
        }
        let refreshFrame = rightmostControl.frame
        return calendarControls.frame.contains(
            CGPoint(x: refreshFrame.midX, y: refreshFrame.midY)
        )
    }

    private func signInToDemoCalendar() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = appLaunchArguments + [
            "-defaultCalendarStartMinutes",
            "480"
        ]
        app.launch()
        let calendarToday = app.buttons["calendar.today"]
        let emailField = app.textFields["login.email"]
        let startupScreenReady = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in calendarToday.exists || emailField.exists },
            object: nil
        )
        guard XCTWaiter.wait(for: [startupScreenReady], timeout: 30) == .completed else {
            attachScreenshot(named: "HANSplanner demo startup timeout")
            return try XCTUnwrap(
                nil,
                "Neither the calendar nor the login form appeared after launching the app."
            )
        }
        if calendarToday.exists {
            return app
        }

        let environment = ProcessInfo.processInfo.environment
        guard
            let email = environment["HANSPLANNER_DEMO_EMAIL"], !email.isEmpty,
            let password = environment["HANSPLANNER_DEMO_PASSWORD"], !password.isEmpty
        else {
            throw XCTSkip("Configure HANSPLANNER_DEMO_EMAIL and HANSPLANNER_DEMO_PASSWORD secrets to run the demo login.")
        }

        let passwordField = app.secureTextFields["login.password"]
        let signInButton = app.buttons["login.signIn"]

        let readyEmailField = try XCTUnwrap(
            emailField.waitForExistence(timeout: 5) ? emailField : nil,
            "The login form should open."
        )
        readyEmailField.tap()
        readyEmailField.typeText(email)
        let loginForm = app.scrollViews["login.form"]
        let keyboard = app.keyboards.firstMatch
        for _ in 0..<3 where keyboard.exists
            && passwordField.frame.maxY > keyboard.frame.minY - 72 {
            loginForm.swipeUp()
        }
        passwordField.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        if !waitForKeyboardFocus(passwordField, timeout: 2) {
            passwordField.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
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
        guard XCTWaiter.wait(for: [loginResponse], timeout: 65) == .completed else {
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
            verificationCodeField.tap()
            if !waitForKeyboardFocus(verificationCodeField, timeout: 2) {
                verificationCodeField.tap()
            }
            guard waitForKeyboardFocus(verificationCodeField, timeout: 5) else {
                attachScreenshot(named: "HANSplanner demo verification code focus failed")
                return try XCTUnwrap(
                    nil,
                    "The verification code field should have keyboard focus before entering the code."
                )
            }
            let code = try generateTOTPCode(secret: secret)
            verificationCodeField.typeText(code)
            signInButton.tap()
        }

        let loginFinished = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                calendarToday.exists || loginError.exists
            },
            object: nil
        )
        let loginFinishedInTime = XCTWaiter.wait(for: [loginFinished], timeout: 65) == .completed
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
        var arguments = [
            "-rememberSession", "YES",
            "-biometricUnlockEnabled", "NO"
        ]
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

    private func waitForKeyboardFocus(_ field: XCUIElement, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hasKeyboardFocus == true"),
            object: field
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    func testDemoLoginOpensCalendarWhenSecretsAreConfigured() throws {
        let app = try signInToDemoCalendar()

        let createEventButton = app.buttons["calendar.createEvent"]
        guard createEventButton.waitForExistence(timeout: 5) else {
            XCTFail("The Create event button should be available.")
            return
        }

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
            if !periodButton.isSelected {
                periodButton.tap()
            }

            let createEventEnabled = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "isEnabled == true"),
                object: createEventButton
            )
            guard XCTWaiter.wait(for: [createEventEnabled], timeout: 60) == .completed else {
                attachScreenshot(named: "HANSplanner Calendar \(period.capitalized) resources unavailable")
                XCTFail("The calendar should finish loading after switching to \(period) view.")
                return
            }

            attachScreenshot(named: "HANSplanner Calendar \(period.capitalized) view")
        }

        guard scrollCalendarControlsToRight(in: app) else {
            attachScreenshot(named: "HANSplanner Calendar controls could not scroll")
            XCTFail("The calendar toolbar should scroll to reveal its trailing controls.")
            return
        }
        let trailingControlIdentifiers = [
            "calendar.filters",
            "calendar.projectDeadlines",
            "calendar.zoomOut",
            "calendar.zoomReset",
            "calendar.zoomIn",
            "calendar.search.toggle",
            "calendar.deleteSelection",
            "calendar.clearSelection",
            "calendar.refresh"
        ]
        for identifier in trailingControlIdentifiers {
            let button = app.buttons[identifier]
            XCTAssertTrue(button.exists, "\(identifier) should exist in the calendar controls.")
        }
        attachScreenshot(named: "HANSplanner Calendar controls scrolled right")
        XCTAssertTrue(
            createEventButton.isHittable,
            "Create event should be visible before opening its editor."
        )

        func openCreateEventEditor(title: String, selecting eventType: String? = nil) -> Bool {
            let eventTypePicker = app.descendants(matching: .any)
                .matching(identifier: "calendar.createEventType")
                .firstMatch

            for _ in 0..<2 {
                if eventTypePicker.exists { break }
                let createEventEnabled = XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "isEnabled == true"),
                    object: createEventButton
                )
                guard XCTWaiter.wait(for: [createEventEnabled], timeout: 10) == .completed else {
                    XCTFail("Create event should be enabled before opening its editor.")
                    return false
                }
                createEventButton.tap()
                if eventTypePicker.waitForExistence(timeout: 5) { break }
            }
            guard eventTypePicker.exists else {
                XCTFail("The create event editor should appear after tapping Create event.")
                return false
            }
            if let eventType = eventType {
                eventTypePicker.tap()
                let eventTypeOption = app.buttons[eventType]
                guard eventTypeOption.waitForExistence(timeout: 5) else {
                    XCTFail("The \(eventType) event type should be available.")
                    return false
                }
                eventTypeOption.tap()
            }
            guard app.navigationBars[title].waitForExistence(timeout: 10) else {
                XCTFail("The \(title) editor should open.")
                return false
            }
            return true
        }

        guard openCreateEventEditor(title: "Create room booking") else { return }
        attachScreenshot(named: "HANSplanner Calendar room booking editor")
        app.buttons["calendar.booking.search"].tap()
        XCTAssertTrue(app.navigationBars["Find booking"].waitForExistence(timeout: 5))
        attachScreenshot(named: "HANSplanner Calendar booking lookup")
        app.navigationBars["Find booking"].buttons["Cancel"].tap()
        let projectSearchButton = app.buttons["calendar.project.search"]
        XCTAssertTrue(projectSearchButton.waitForExistence(timeout: 5))
        XCTAssertTrue(projectSearchButton.isHittable)
        projectSearchButton.tap()
        XCTAssertTrue(app.navigationBars["Find project"].waitForExistence(timeout: 5))
        attachScreenshot(named: "HANSplanner Calendar project lookup")
        app.navigationBars["Find project"].buttons["Cancel"].tap()
        let accountRelationButton = app.buttons["calendar.booking.relation.account"]
        XCTAssertTrue(accountRelationButton.waitForExistence(timeout: 5))
        accountRelationButton.tap()
        XCTAssertTrue(app.navigationBars["Find relation"].waitForExistence(timeout: 5))
        attachScreenshot(named: "HANSplanner Calendar relation lookup")
        app.navigationBars["Find relation"].buttons["Cancel"].tap()

        let agencyRelationButton = app.buttons["calendar.booking.relation.agency"]
        let productionCompanyRelationButton = app.buttons["calendar.booking.relation.productionCompany"]
        for _ in 0..<4 {
            if productionCompanyRelationButton.exists { break }
            app.swipeUp()
        }
        XCTAssertTrue(agencyRelationButton.waitForExistence(timeout: 5))
        XCTAssertTrue(productionCompanyRelationButton.waitForExistence(timeout: 5))
        app.navigationBars["Create room booking"].buttons["Cancel"].tap()

        for (eventType, title, screenshotName) in [
            (
                "Employee event",
                "Create employee event",
                "HANSplanner Calendar employee event editor"
            ),
            (
                "Agenda event",
                "New agenda event",
                "HANSplanner Calendar agenda event editor"
            ),
            (
                "Equipment event",
                "Create equipment event",
                "HANSplanner Calendar equipment editor"
            )
        ] {
            guard openCreateEventEditor(title: title, selecting: eventType) else { return }
            attachScreenshot(named: screenshotName)
            app.navigationBars[title].buttons["Cancel"].tap()
        }

        guard scrollCalendarControlsToRight(in: app) else {
            attachScreenshot(named: "HANSplanner Calendar search controls missing")
            XCTFail("The calendar toolbar should scroll to reveal its search control.")
            return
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
        let fileLibraryTab = tabBar.buttons["tab.files"]
        XCTAssertTrue(fileLibraryTab.waitForExistence(timeout: 5))
        fileLibraryTab.tap()
        let loadedContent = app.descendants(matching: .any)["fileLibrary.content.loaded"]
        let loadError = app.descendants(matching: .any)["fileLibrary.loadError"]
        let libraryFinishedLoading = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in loadedContent.exists || loadError.exists },
            object: nil
        )
        guard XCTWaiter.wait(for: [libraryFinishedLoading], timeout: 90) == .completed else {
            attachScreenshot(named: "HANSplanner File Library loading timeout")
            XCTFail("The File Library should finish loading within 90 seconds.")
            return
        }
        guard !loadError.exists else {
            attachScreenshot(named: "HANSplanner File Library loading error")
            XCTFail("The File Library should load before continuing.")
            return
        }
        attachScreenshot(named: "HANSplanner File Library screen")

        let calendarTab = tabBar.buttons["tab.calendar"]
        XCTAssertTrue(calendarTab.waitForExistence(timeout: 5))
        calendarTab.tap()

        let projectsTab = tabBar.buttons["tab.projects"]
        XCTAssertTrue(projectsTab.waitForExistence(timeout: 5))
        projectsTab.tap()
        XCTAssertTrue(app.textFields["projects.search"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["calendar.navigationMenu"].exists)
        XCTAssertTrue(app.buttons["projects.create"].exists)
        XCTAssertFalse(app.buttons["Sign out"].exists)
        attachScreenshot(named: "HANSplanner Projects screen")

        let relationsTab = tabBar.buttons["tab.relations"]
        XCTAssertTrue(relationsTab.waitForExistence(timeout: 5))
        relationsTab.tap()
        XCTAssertTrue(app.buttons["relations.clients"].waitForExistence(timeout: 10))
        attachScreenshot(named: "HANSplanner Relations screen")

        let clientsLink = app.buttons["relations.clients"]
        XCTAssertTrue(clientsLink.waitForExistence(timeout: 5))
        clientsLink.tap()
        XCTAssertTrue(app.staticTexts["Clients"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["calendar.navigationMenu"].exists)
        XCTAssertTrue(app.buttons["clients.back"].exists)
        attachScreenshot(named: "HANSplanner Clients screen")
        app.buttons["clients.back"].tap()

        let contactsLink = app.buttons["relations.contacts"]
        XCTAssertTrue(contactsLink.waitForExistence(timeout: 5))
        contactsLink.tap()
        XCTAssertTrue(app.staticTexts["Contacts"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["calendar.navigationMenu"].exists)
        XCTAssertTrue(app.buttons["contacts.back"].exists)
        attachScreenshot(named: "HANSplanner Contacts screen")

        calendarTab.tap()
        let navigationMenuButton = app.buttons["calendar.navigationMenu"]
        XCTAssertTrue(navigationMenuButton.waitForExistence(timeout: 5))
        navigationMenuButton.tap()
        let settingsMenuItem = app.buttons["calendar.navigationMenu.settings"]
        XCTAssertTrue(settingsMenuItem.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["calendar.navigationMenu.account"].exists)
        settingsMenuItem.tap()
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 10))
        attachScreenshot(named: "HANSplanner Settings screen")
        XCTAssertFalse(app.navigationBars.buttons["Back"].exists)
        let settingsBackButton = app.buttons["appHeader.back"]
        XCTAssertTrue(settingsBackButton.exists)
        settingsBackButton.tap()
        XCTAssertTrue(app.staticTexts["Calendar"].waitForExistence(timeout: 5))
        tapTab(named: "Settings", in: app)
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 5))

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
        XCTAssertTrue(tabBar.buttons["tab.calendar"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Instellingen"].waitForExistence(timeout: 5))

        tapTab(named: "Account", in: app)
        XCTAssertTrue(app.staticTexts["Sessie"].waitForExistence(timeout: 5))
        tapTab(named: "Instellingen", in: app)

        XCTAssertTrue(applicationLanguagePicker.waitForExistence(timeout: 5))
        applicationLanguagePicker.tap()
        let englishLanguage = app.descendants(matching: .any)
            .matching(identifier: "settings.applicationLanguage.en")
            .firstMatch
        XCTAssertTrue(englishLanguage.waitForExistence(timeout: 5))
        englishLanguage.tap()
        let englishCalendarTab = tabBar.buttons["tab.calendar"]
        XCTAssertTrue(englishCalendarTab.waitForExistence(timeout: 5))
        XCTAssertEqual(englishCalendarTab.label, "Calendar")

        tapTab(named: "Account", in: app)
        XCTAssertTrue(app.staticTexts["Account"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.navigationBars.buttons["Back"].exists)
        XCTAssertTrue(app.buttons["appHeader.back"].exists)
        attachScreenshot(named: "HANSplanner Account screen")
    }

    private func tapTab(named name: String, in app: XCUIApplication) {
        let tabIdentifier: String?
        switch name {
        case "File Library":
            tabIdentifier = "tab.files"
        case "Calendar":
            tabIdentifier = "tab.calendar"
        case "Projects":
            tabIdentifier = "tab.projects"
        case "Relations":
            tabIdentifier = "tab.relations"
        default:
            tabIdentifier = nil
        }

        if let tabIdentifier {
            let tabBarButton = app.tabBars.buttons[tabIdentifier]
            XCTAssertTrue(tabBarButton.waitForExistence(timeout: 5))
            tabBarButton.tap()
            return
        }

        let navigationMenu = app.buttons["calendar.navigationMenu"]
        for _ in 0..<3 where !navigationMenu.exists {
            let nativeBackButton = app.buttons["BackButton"]
            let backButton = nativeBackButton.exists
                ? nativeBackButton
                : app.buttons["appHeader.back"]
            guard backButton.waitForExistence(timeout: 2) else { break }
            backButton.tap()
        }

        XCTAssertTrue(navigationMenu.waitForExistence(timeout: 5))
        navigationMenu.tap()
        let menuItemIdentifier = name == "Account"
            ? "calendar.navigationMenu.account"
            : "calendar.navigationMenu.settings"
        let overflowItem = app.descendants(matching: .any)
            .matching(identifier: menuItemIdentifier)
            .firstMatch
        XCTAssertTrue(overflowItem.waitForExistence(timeout: 5))
        overflowItem.tap()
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
