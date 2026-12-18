import XCTest

/// Ride suggestions in Week with fixture weather. `-calendarAccess` stands in for calendar access, so
/// no test depends on the system permission dialog. `-calendarStub` answers for the system editor,
/// except in the test that opens the real one.
final class CalendarTests: XCTestCase {
    @MainActor
    private func launch(calendar stub: String?, access: String) throws -> XCUIApplication {
        #if !DEBUG
            throw XCTSkip("Uses debug-only launch arguments")
        #else
            let app = XCUIApplication()
            app.launchArguments += [
                "-accessStub", "active", "-skipFirstRun", "YES", "-resetPreferences", "YES", "-locationStub",
                "granted", "-weatherSource", "fixture", "-weatherScenario", "clearDay", "-fixedNow",
                "2026-06-08T06:00",
            ]
            app.launchArguments += ["-calendarAccess", access]
            if let stub { app.launchArguments += ["-calendarStub", stub] }
            app.launch()
            XCTAssertTrue(app.descendants(matching: .any)["today.word"].waitForExistence(timeout: 15))
            // Ride suggestions are off until the rider turns them on in Alerts.
            app.tabBars.buttons["Week"].tap()
            XCTAssertTrue(app.buttons.matching(identifier: "week.row").firstMatch.waitForExistence(timeout: 15))
            XCTAssertFalse(app.buttons["suggestion.add"].exists)
            app.tabBars.buttons["Alerts"].tap()
            let toggle = app.switches["alerts.suggestions"]
            for _ in 0..<4 where !toggle.exists { app.swipeUp() }
            XCTAssertTrue(toggle.waitForExistence(timeout: 15))
            toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
            app.tabBars.buttons["Week"].tap()
            return app
        #endif
    }

    // Scenario: ride-calendar: One-tap save
    @MainActor
    func testOneTapSaveMarksItAddedWithoutTheEditor() throws {
        let app = try launch(calendar: nil, access: "allowed")
        let add = app.buttons.matching(identifier: "suggestion.add").firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 15))
        let before = app.buttons.matching(identifier: "suggestion.add").count
        add.tap()
        XCTAssertTrue(app.buttons["suggestion.added"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.buttons.matching(identifier: "suggestion.add").count, before - 1)
        XCTAssertFalse(app.buttons["Cancel"].exists)
        XCTAssertEqual(app.alerts.count, 0)
    }

    // Scenario: ride-calendar: Picking a calendar
    @MainActor
    func testPickingACalendarShowsItInAlerts() throws {
        let app = try launch(calendar: nil, access: "allowed")
        app.tabBars.buttons["Alerts"].tap()
        let choice = app.buttons["alerts.calendar"]
        for _ in 0..<4 where !choice.exists { app.swipeUp() }
        XCTAssertTrue(choice.waitForExistence(timeout: 15))
        XCTAssertTrue(choice.label.contains("Default calendar"))
        choice.tap()
        let rides = app.buttons["Rides"]
        XCTAssertTrue(rides.waitForExistence(timeout: 15))
        rides.tap()
        XCTAssertTrue(choice.waitForExistence(timeout: 15))
        XCTAssertTrue(choice.label.contains("Rides"))
        app.tabBars.buttons["Week"].tap()
        let add = app.buttons.matching(identifier: "suggestion.add").firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 15))
        add.tap()
        XCTAssertTrue(app.buttons["suggestion.added"].waitForExistence(timeout: 15))
    }

    // Scenario: ride-calendar: Saving a ride
    @MainActor
    func testSavingARideMarksItAdded() throws {
        let app = try launch(calendar: "save", access: "denied")
        let add = app.buttons.matching(identifier: "suggestion.add").firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 15))
        let before = app.buttons.matching(identifier: "suggestion.add").count
        add.tap()
        XCTAssertTrue(app.buttons["suggestion.added"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.buttons.matching(identifier: "suggestion.add").count, before - 1)
        XCTAssertEqual(app.alerts.count, 0)
    }

    // Scenario: ride-calendar: Cancelling
    @MainActor
    func testCancellingKeepsTheSuggestion() throws {
        let app = try launch(calendar: "cancel", access: "denied")
        let add = app.buttons.matching(identifier: "suggestion.add").firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 15))
        let before = app.buttons.matching(identifier: "suggestion.add").count
        add.tap()
        XCTAssertFalse(app.buttons["suggestion.added"].waitForExistence(timeout: 2))
        XCTAssertEqual(app.buttons.matching(identifier: "suggestion.add").count, before)
    }

    // With calendar access declined, the real system editor opens without a permission prompt, and
    // Alerts says why.
    // Scenario: ride-calendar: Saving a ride
    // Scenario: ride-calendar: Access declined
    @MainActor
    func testTheSystemEditorOpensWithoutAPermissionPrompt() throws {
        let app = try launch(calendar: nil, access: "denied")
        // Checked first: the tab bar isn't hittable for a while after the system editor closes.
        app.tabBars.buttons["Alerts"].tap()
        let note = app.staticTexts["alerts.calendarOff"]
        for _ in 0..<4 where !note.exists { app.swipeUp() }
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        XCTAssertTrue(note.label.contains("Calendar access is off"))
        app.tabBars.buttons["Week"].tap()
        let add = app.buttons.matching(identifier: "suggestion.add").firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 15))
        add.tap()
        // The editor runs in a system process and can take over 10 seconds on a busy simulator.
        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 30))
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertEqual(springboard.alerts.count, 0)
        XCTAssertEqual(app.alerts.count, 0)
        cancel.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 15))
    }
}
