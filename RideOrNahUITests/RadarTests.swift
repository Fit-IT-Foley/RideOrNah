import XCTest

/// The Radar tab on fixture weather with a fixed clock (Monday 8:20 AM), so every area's call is
/// the same on every run.
final class RadarTests: XCTestCase {
    @MainActor
    private func launch(scenario: String, access: String = "active") throws -> XCUIApplication {
        #if !DEBUG
            throw XCTSkip("Uses debug-only fixture weather")
        #else
            let app = XCUIApplication()
            app.launchArguments += [
                "-accessStub", access, "-skipFirstRun", "YES", "-resetPreferences", "YES", "-locationStub", "granted",
                "-weatherSource", "fixture", "-weatherScenario", scenario, "-fixedNow", "2026-06-08T08:20",
            ]
            app.launch()
            return app
        #endif
    }

    /// Opens Radar, waits for its areas and scrolls the hour control into view.
    @MainActor
    private func openRadar(_ app: XCUIApplication) -> XCUIElement {
        app.tabBars.buttons["Radar"].tap()
        XCTAssertTrue(app.buttons["radar.area.here"].waitForExistence(timeout: 20))
        app.staticTexts["radar.clear"].swipeUp()
        let hour = app.sliders["radar.hour"]
        XCTAssertTrue(hour.waitForExistence(timeout: 10))
        return hour
    }

    @MainActor
    private func move(_ hour: XCUIElement, by steps: Int) {
        for _ in 0..<steps { hour.increment() }
    }

    // Scenario: ride-radar: Opening the Radar tab
    @MainActor
    func testOpeningTheRadarTabShowsNineAreasAtTheCurrentHour() throws {
        let app = try launch(scenario: "clearDay")
        let hour = openRadar(app)
        let areas = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'radar.area.'"))
        XCTAssertEqual(areas.count, 9)
        XCTAssertTrue(app.buttons["radar.area.here"].label.hasPrefix("Here, 8 AM: Ride"))
        XCTAssertEqual(app.staticTexts["radar.clear"].label, "8 AM · now: Clear everywhere within 25 mi")
        XCTAssertTrue((hour.value as? String)?.hasPrefix("8 AM, now") == true)
        XCTAssertTrue(app.descendants(matching: .any)["radar.map"].exists)
    }

    // Scenario: ride-radar: Scrubbing to the evening commute
    @MainActor
    func testMovingToFivePMShowsTheWestAsNah() throws {
        let app = try launch(scenario: "westEveningFront")
        let hour = openRadar(app)
        XCTAssertTrue(app.buttons["radar.area.w"].label.hasPrefix("West, 8 AM: Ride"))
        move(hour, by: 9)
        XCTAssertTrue((hour.value as? String)?.hasPrefix("5 PM") == true)
        XCTAssertTrue(app.buttons["radar.area.w"].label.hasPrefix("West, 5 PM: Nah"))
        XCTAssertTrue(app.buttons["radar.area.e"].label.hasPrefix("East, 5 PM: Ride"))
    }

    // Scenario: ride-radar: Area read aloud
    @MainActor
    func testAreaReadsItsDirectionHourVerdictAndReason() throws {
        let app = try launch(scenario: "westEveningFront")
        let hour = openRadar(app)
        move(hour, by: 10)
        let northwest = app.buttons["radar.area.nw"].label
        XCTAssertTrue(northwest.hasPrefix("Northwest, 6 PM: Nah"), northwest)
        XCTAssertTrue(northwest.contains("Rain"), northwest)
    }

    // Scenario: ride-radar: Radar attribution
    @MainActor
    func testRadarShowsTheWeatherAttribution() throws {
        let app = try launch(scenario: "clearDay")
        _ = openRadar(app)
        let screen = app.scrollViews["radar.screen"]
        XCTAssertTrue(screen.descendants(matching: .any)["attribution.mark"].exists)
        XCTAssertTrue(screen.descendants(matching: .any)["attribution.link"].exists)
    }

    // Scenario: subscription: Radar without access
    @MainActor
    func testRadarWithoutAccessShowsNoAreas() throws {
        let app = try launch(scenario: "clearDay", access: "inactive")
        XCTAssertTrue(app.buttons["locked.seePlans"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Radar"].tap()
        let screen = app.scrollViews["radar.screen"]
        XCTAssertTrue(screen.waitForExistence(timeout: 10))
        XCTAssertTrue(screen.buttons["locked.seePlans"].exists)
        XCTAssertFalse(app.buttons["radar.area.here"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["radar.map"].exists)
    }
}
