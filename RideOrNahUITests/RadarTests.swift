import XCTest

/// The Radar tab on fixture weather with a fixed clock (Monday 8:20 AM), so every area's call is
/// the same on every run.
final class RadarTests: XCTestCase {
    @MainActor
    private func launch(scenario: String, access: String = "active", rain: String = "storm") throws -> XCUIApplication {
        #if !DEBUG
            throw XCTSkip("Uses debug-only fixture weather")
        #else
            let app = XCUIApplication()
            app.launchArguments += [
                "-accessStub", access, "-skipFirstRun", "YES", "-resetPreferences", "YES", "-locationStub", "granted",
                "-weatherSource", "fixture", "-weatherScenario", scenario, "-fixedNow", "2026-06-08T08:20",
                "-rainSource", "fixture", "-rainScenario", rain,
            ]
            app.launch()
            return app
        #endif
    }

    /// Opens Radar, waits for its areas and scrolls the hour control, which sits in the map's
    /// bottom panel, clear of the floating tab bar.
    @MainActor
    private func openRadar(_ app: XCUIApplication) -> XCUIElement {
        app.tabBars.buttons["Radar"].tap()
        XCTAssertTrue(app.buttons["radar.area.here"].waitForExistence(timeout: 20))
        let hour = app.sliders["radar.hour"]
        XCTAssertTrue(hour.waitForExistence(timeout: 10))
        let tabBar = app.tabBars.firstMatch
        for _ in 0..<4 where hour.frame.maxY > tabBar.frame.minY - 8 {
            app.staticTexts["radar.clear"].exists
                ? app.staticTexts["radar.clear"].swipeUp(velocity: .slow) : app.scrollViews["radar.screen"].swipeUp()
        }
        XCTAssertLessThan(hour.frame.maxY, tabBar.frame.minY)
        return hour
    }

    /// Taps the hour on the strip. The strip runs from 8 AM to 11 PM (16 hours), with the first
    /// and last bars 14 pt in from the edges, as `HourScrubber` lays them out.
    @MainActor
    private func select(_ hour: Int, on scrubber: XCUIElement) {
        let frame = scrubber.frame
        let step = (frame.width - 28) / 15
        let x = 14 + CGFloat(hour - 8) * step
        scrubber.coordinate(withNormalizedOffset: CGVector(dx: x / frame.width, dy: 40 / frame.height)).tap()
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

    // Scenario: ride-radar: No pickers on Radar
    @MainActor
    func testRadarShowsProfilePlaceAndRadiusWithoutPickers() throws {
        let app = try launch(scenario: "clearDay")
        XCTAssertTrue(app.descendants(matching: .any)["today.word"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Radar"].tap()
        let riding = app.descendants(matching: .any)["radar.riding"]
        XCTAssertTrue(riding.waitForExistence(timeout: 15))
        XCTAssertEqual(riding.label, "My Bike, Current location, 25 mi. Change them in Settings.")
        for chip in ["radar.profileChip", "radar.placeChip", "radar.radiusChip"] {
            XCTAssertFalse(app.buttons[chip].exists, chip)
        }
    }

    // Scenario: ride-radar: Scrubbing to the evening commute
    @MainActor
    func testMovingToFivePMShowsTheWestAsNah() throws {
        let app = try launch(scenario: "westEveningFront")
        let hour = openRadar(app)
        XCTAssertTrue(app.buttons["radar.area.w"].label.hasPrefix("West, 8 AM: Ride"))
        select(17, on: hour)
        XCTAssertTrue((hour.value as? String)?.hasPrefix("5 PM") == true)
        XCTAssertTrue(app.buttons["radar.area.w"].label.hasPrefix("West, 5 PM: Nah"))
        XCTAssertTrue(app.buttons["radar.area.e"].label.hasPrefix("East, 5 PM: Ride"))
        keepScreenshot(of: app, named: "Radar at 5 PM, map")
        app.scrollViews["radar.screen"].swipeUp()
        keepScreenshot(of: app, named: "Radar at 5 PM, timeline and reasons")
    }

    /// Kept in the result bundle, and exported by CI, to compare with the canvas's Radar boards.
    @MainActor
    private func keepScreenshot(of app: XCUIApplication, named name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    // Scenario: ride-radar: Area read aloud
    @MainActor
    func testAreaReadsItsDirectionHourVerdictAndReason() throws {
        let app = try launch(scenario: "westEveningFront")
        let hour = openRadar(app)
        select(18, on: hour)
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
        XCTAssertFalse(app.buttons["Live radar"].exists)
    }

    // MARK: Quick glance playback

    @MainActor
    func testPlayInQuickGlanceMovesTheHourAndPauseStopsIt() throws {
        let app = try launch(scenario: "clearDay")
        let hour = openRadar(app)
        XCTAssertTrue((hour.value as? String)?.hasPrefix("8 AM") == true)
        app.buttons["radar.play"].tap()
        let moved = NSPredicate(format: "NOT (value BEGINSWITH '8 AM')")
        expectation(for: moved, evaluatedWith: hour)
        waitForExpectations(timeout: 10)
        app.buttons["radar.play"].tap()
        let paused = hour.value as? String
        sleep(2)
        XCTAssertEqual(hour.value as? String, paused)
    }

    // MARK: Live radar

    /// Switches to Live radar and waits for its line.
    @MainActor
    private func openLiveRadar(_ app: XCUIApplication) -> XCUIElement {
        app.tabBars.buttons["Radar"].tap()
        let live = app.buttons["Live radar"]
        XCTAssertTrue(live.waitForExistence(timeout: 20))
        live.tap()
        let answer = app.staticTexts["radar.answer"]
        XCTAssertTrue(answer.waitForExistence(timeout: 20))
        return answer
    }

    // Scenario: live-rain: Opening Live radar
    @MainActor
    func testOpeningLiveRadarShowsRainItsTimeAndCredit() throws {
        let app = try launch(scenario: "clearDay")
        let answer = openLiveRadar(app)
        let heavy = NSPredicate(format: "label CONTAINS 'Heavy 13 mi NW, moving east.'")
        expectation(for: heavy, evaluatedWith: answer)
        waitForExpectations(timeout: 20)
        XCTAssertTrue(answer.label.contains("Latest · observed 8:15 AM"), answer.label)
        XCTAssertTrue(answer.label.contains("Light rain here."), answer.label)
        let frame = app.sliders["radar.frame"]
        XCTAssertTrue(frame.waitForExistence(timeout: 10))
        XCTAssertEqual(frame.value as? String, "8:15 AM, 5 minutes ago, latest")
        keepScreenshot(of: app, named: "Live radar, map")
        let screen = app.scrollViews["radar.screen"]
        screen.swipeUp()
        screen.swipeUp()
        let row = app.buttons["radar.near.0"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(
            row.label.hasPrefix("Heavy rain, 13 miles northwest, moving east at 15 miles per hour"), row.label)
        let credit = app.staticTexts["radar.credit"]
        XCTAssertTrue(credit.waitForExistence(timeout: 10))
        XCTAssertEqual(credit.label, "Radar: NOAA NEXRAD via the Iowa Environmental Mesonet, Iowa State University")
        XCTAssertTrue(screen.descendants(matching: .any)["attribution.mark"].exists)
        keepScreenshot(of: app, named: "Live radar, key and Near you")
    }

    // Scenario: live-rain: Roads always shown
    @MainActor
    func testNeitherViewOffersARoadsLayer() throws {
        let app = try launch(scenario: "clearDay")
        _ = openRadar(app)
        XCTAssertTrue(app.switches["radar.layer.paths"].exists)
        XCTAssertFalse(app.switches["radar.layer.roads"].exists)
        _ = openLiveRadar(app)
        XCTAssertTrue(app.switches["radar.layer.areas"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.switches["radar.layer.roads"].exists)
    }

    // Scenario: live-rain: Reasons for an area in Live radar
    @MainActor
    func testSelectingAnAreaInLiveRadarShowsItsReasons() throws {
        let app = try launch(scenario: "stormToTheNorth")
        _ = openLiveRadar(app)
        XCTAssertFalse(app.descendants(matching: .any)["radar.reasons"].exists)
        app.switches["radar.layer.areas"].tap()
        let north = app.buttons["radar.area.n"]
        XCTAssertTrue(north.waitForExistence(timeout: 10))
        north.tap()
        let reasons = app.descendants(matching: .any)["radar.reasons"]
        let screen = app.scrollViews["radar.screen"]
        for _ in 0..<3 where !reasons.isHittable { screen.swipeUp() }
        XCTAssertTrue(reasons.waitForExistence(timeout: 10))
        let label = reasons.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ")
        XCTAssertTrue(label.lowercased().contains("north · 8 am"), label)
        XCTAssertTrue(label.lowercased().contains("thunderstorm"), label)
    }

    // Scenario: live-rain: Near you without radar
    @MainActor
    func testNearYouIsHiddenWithoutRadar() throws {
        let app = try launch(scenario: "clearDay", rain: "offline")
        let answer = openLiveRadar(app)
        let card = app.descendants(matching: .any)["radar.noData"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertTrue(card.label.contains("No connection"), card.label)
        XCTAssertTrue(answer.label.contains("The ride areas still work."), answer.label)
        XCTAssertFalse(app.buttons["radar.play"].isEnabled)
        app.scrollViews["radar.screen"].swipeUp()
        XCTAssertFalse(app.descendants(matching: .any)["radar.nearYou"].exists)
        XCTAssertFalse(app.staticTexts["radar.credit"].exists)
    }

    // Scenario: live-rain: Live radar outside North America
    @MainActor
    func testLiveRadarSaysItIsNotAvailableAndTheAreasStillWork() throws {
        let app = try launch(scenario: "clearDay", rain: "unavailable")
        let answer = openLiveRadar(app)
        let card = app.descendants(matching: .any)["radar.noData"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertTrue(card.label.contains("Not available here"), card.label)
        XCTAssertTrue(answer.label.contains("isn't available here"), answer.label)
        app.buttons["Quick glance"].tap()
        XCTAssertTrue(app.buttons["radar.area.here"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["radar.area.here"].label.hasPrefix("Here, 8 AM: Ride"))
    }
}
