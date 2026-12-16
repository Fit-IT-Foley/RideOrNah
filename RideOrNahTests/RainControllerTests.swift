import Foundation
import LiveRain
import Presentation
import RiderSettings
import Testing
import VerdictEngine
import WeatherData

@testable import RideOrNah

/// The Radar's rain side over the rain fixture, stepped by hand on a movable clock.
@MainActor
struct RainControllerTests {
    final class FixtureBox: @unchecked Sendable {
        var fixtures: [RainFixture] = []
        var last: RainFixture { fixtures.last! }
        /// Every URL any fixture was asked for.
        var requested: [URL] { fixtures.flatMap(\.requested) }
        var tileRequests: [URL] { fixtures.flatMap { $0.tileRequests() } }
    }

    struct Rig {
        let clock: MovableClock
        let model: AppModel
        let forecast: ForecastController
        let rain: RainController
        let box: FixtureBox
        let defaults: UserDefaults
    }

    static func rig(
        _ scenario: RainFixture.Scenario = .storm, at time: Date = ForecastControllerTests.monday(8, 16),
        weather: FixtureProvider.Scenario = .clearDay, defaults: UserDefaults? = nil,
        settings: RadarSettings = RadarSettings()
    ) async -> Rig {
        let clock = MovableClock(time)
        let (forecast, model) = ForecastControllerTests.controller(clock: clock, scenario: weather)
        await forecast.refresh(.foreground)
        let defaults = defaults ?? UserDefaults(suiteName: "rain-controller-\(UUID().uuidString)")!
        let box = FixtureBox()
        let directory = FileManager.default.temporaryDirectory.appending(path: "RainController-\(UUID().uuidString)")
        let budget = RainTileBudget(suiteName: "rain-controller-\(UUID().uuidString)")
        let rain = RainController(
            defaults: defaults, clock: clock.function, calendar: .current, units: { .imperial }, namer: NoPlaceNamer(),
            settings: settings,
            makeLoader: { center in
                let fixture = RainFixture(scenario: scenario, center: center, clock: clock.function)
                box.fixtures.append(fixture)
                return RainLoader(
                    fetcher: fixture, cache: RainTileCache(directory: directory), budget: budget, calendar: .current,
                    clock: clock.function, coverage: fixture.coverage)
            })
        rain.runsOnItsOwn = false
        rain.update(
            place: forecast.place, radius: model.preferences!.radius(on: clock.now, calendar: .current),
            locked: forecast.isLocked)
        return Rig(clock: clock, model: model, forecast: forecast, rain: rain, box: box, defaults: defaults)
    }

    static func openLive(_ rig: Rig) async {
        rig.rain.setOnScreen(true)
        rig.rain.setMode(.live)
        await rig.rain.step()
    }

    // Scenario: live-rain: Radar opens on Live radar
    @Test("Radar opens on Live radar")
    func radarOpensOnLiveRadar() async {
        let rig = await Self.rig()
        #expect(rig.rain.mode == .live)
        rig.rain.setOnScreen(true)
        await rig.rain.step()
        #expect(rig.rain.drawsRain)
        #expect(rig.rain.stopIndex == rig.rain.latestStop)
        #expect(rig.rain.drawnFrame == ForecastControllerTests.monday(8, 10))
    }

    // Scenario: live-rain: Quick glance as the default view
    @Test("Quick glance as the default view")
    func quickGlanceAsTheDefaultView() async {
        let rig = await Self.rig(settings: RadarSettings(defaultView: .glance))
        rig.rain.setOnScreen(true)
        await rig.rain.step()
        #expect(rig.rain.mode == .glance)
        #expect(!rig.rain.drawsRain)
        #expect(!rig.rain.wantsRain)
        #expect(rig.box.requested.isEmpty)
    }

    @Test func choosingADefaultInSettingsShowsIt() async {
        let rig = await Self.rig()
        rig.rain.apply(RadarSettings(defaultView: .glance))
        #expect(rig.rain.mode == .glance)
        rig.rain.setMode(.live)
        // The same choice again leaves the view on screen alone.
        rig.rain.apply(RadarSettings(defaultView: .glance))
        #expect(rig.rain.mode == .live)
        rig.rain.apply(RadarSettings(defaultView: .live))
        #expect(rig.rain.mode == .live)
    }

    // Scenario: live-rain: Opening Live radar
    @Test("Opening Live radar, in the controller")
    func openingLiveRadarInTheController() async throws {
        let rig = await Self.rig()
        await Self.openLive(rig)
        let content = try #require(rig.rain.content)
        #expect(rig.rain.drawnFrame == ForecastControllerTests.monday(8, 10))
        #expect(content.eyebrow == "Latest · observed 8:10 AM")
        #expect(content.credit == RainService.iem.credit)
        #expect(rig.rain.drawsRain)
    }

    // Scenario: live-rain: Switching views keeps the default
    @Test("Switching views keeps the default")
    func switchingViewsKeepsTheDefault() async {
        let rig = await Self.rig()
        rig.rain.setMode(.glance)
        let relaunched = await Self.rig(defaults: rig.defaults)
        #expect(relaunched.rain.mode == .live)
        // The last view a build before Settings' choice stored is ignored, and cleared.
        rig.defaults.set("glance", forKey: "radar.view")
        let older = await Self.rig(defaults: rig.defaults)
        #expect(older.rain.mode == .live)
        #expect(rig.defaults.string(forKey: "radar.view") == nil)
    }

    // Scenario: live-rain: Hourly radar steps
    @Test("Hourly radar steps, fewer frames for longer steps")
    func hourlyRadarStepsLoadFewerFrames() async {
        var frames: [RadarSettings.Step: Int] = [:]
        for step in RadarSettings.Step.allCases {
            let rig = await Self.rig(settings: RadarSettings(liveStep: step))
            rig.rain.setLayers(RainController.Layers(areas: false, paths: false), for: .live)
            await Self.openLive(rig)
            rig.rain.togglePlay()
            #expect(rig.rain.playback.isPlaying)
            await rig.rain.loadLoop()
            let stamps = Set(
                rig.box.tileRequests.compactMap { $0.path().split(separator: "/").first { $0.hasPrefix("ridge::") } })
            frames[step] = stamps.count
            #expect(rig.rain.content?.stops.count == stamps.count)
        }
        #expect(frames == [.minutes15: 5, .minutes30: 3, .hour: 2])
        // The old timeline loaded 13 frames for a loop.
        #expect(frames.values.allSatisfy { $0 <= 13 })
    }

    @Test func changingTheStepGoesToTheNewestStop() async {
        let rig = await Self.rig()
        await Self.openLive(rig)
        rig.rain.select(stop: 1)
        rig.rain.togglePlay()
        rig.rain.apply(RadarSettings(liveStep: .hour))
        #expect(!rig.rain.playback.isPlaying)
        #expect(rig.rain.latestStop == 1)
        #expect(rig.rain.stopIndex == 1)
        #expect(rig.rain.content?.stops.map(\.tick) == ["−60m", "Latest"])
        #expect(rig.rain.mode == .live)
    }

    // Scenario: live-rain: Layers kept per view
    @Test("Layers kept per view")
    func layersKeptPerView() async {
        let rig = await Self.rig()
        rig.rain.setMode(.live)
        var live = rig.rain.layers(for: .live)
        live.areas = true
        rig.rain.setLayers(live, for: .live)
        rig.rain.setMode(.glance)
        rig.rain.setMode(.live)
        #expect(rig.rain.layers(for: .live).areas)
        #expect(rig.rain.layers(for: .glance) == RainController.defaultLayers[.glance])
        let relaunched = await Self.rig(defaults: rig.defaults)
        #expect(relaunched.rain.layers(for: .live).areas)
    }

    @Test("Layers saved with the old Roads layer still load")
    func layersSavedWithRoadsStillLoad() async {
        let rig = await Self.rig()
        rig.defaults.set(Data(#"{"areas":true,"paths":false,"roads":false}"#.utf8), forKey: "radar.layers.live")
        let relaunched = await Self.rig(defaults: rig.defaults)
        #expect(relaunched.rain.layers(for: .live) == RainController.Layers(areas: true, paths: false))
    }

    // Scenario: live-rain: Live radar while locked
    @Test("Live radar while locked")
    func liveRadarWhileLocked() async {
        let rig = await Self.rig()
        rig.forecast.setLocked(true)
        rig.rain.update(place: rig.forecast.place, radius: .km40, locked: true)
        await Self.openLive(rig)
        #expect(!rig.rain.wantsRain)
        #expect(rig.box.requested.isEmpty)
    }

    // Scenario: live-rain: Switching views stops playback
    @Test("Switching views stops playback")
    func switchingViewsStopsPlayback() async {
        let rig = await Self.rig()
        await Self.openLive(rig)
        rig.rain.select(stop: 1)
        rig.rain.togglePlay()
        #expect(rig.rain.playback.isPlaying)
        rig.rain.setMode(.glance)
        #expect(!rig.rain.playback.isPlaying)
        rig.rain.setMode(.live)
        #expect(rig.rain.stopIndex == rig.rain.latestStop)
    }

    // Scenario: live-rain: Storm paths off
    @Test("Storm paths off")
    func stormPathsOff() async {
        let rig = await Self.rig()
        rig.rain.setMode(.live)
        var layers = rig.rain.layers(for: .live)
        layers.paths = false
        rig.rain.setLayers(layers, for: .live)
        rig.rain.setOnScreen(true)
        await rig.rain.step()
        let tiles = rig.box.tileRequests
        #expect(!tiles.isEmpty)
        let stamps = Set(tiles.compactMap { $0.path().split(separator: "/").first { $0.hasPrefix("ridge::") } })
        #expect(stamps.count == 1)
        #expect(rig.rain.tracks.allSatisfy { !$0.isTracked })
    }

    // Scenario: live-rain: Storm paths in Quick glance
    @Test("Storm paths in Quick glance")
    func stormPathsInQuickGlance() async {
        let rig = await Self.rig()
        let before = rig.forecast.radar
        rig.rain.setMode(.glance)
        var layers = rig.rain.layers(for: .glance)
        layers.paths = true
        rig.rain.setLayers(layers, for: .glance)
        rig.rain.setOnScreen(true)
        await rig.rain.step()
        #expect(rig.rain.mode == .glance && !rig.rain.drawsRain)
        #expect(rig.rain.tracks.contains { $0.path != nil && ($0.heading ?? 0) > 60 && ($0.heading ?? 0) < 120 })
        #expect(rig.forecast.radar == before)
    }

    // Scenario: live-rain: Selecting a storm in Near you
    @Test("Selecting a storm in Near you")
    func selectingAStormInNearYou() async throws {
        let rig = await Self.rig()
        await Self.openLive(rig)
        let rows = try #require(rig.rain.content?.rows)
        #expect(rows.count == 2)
        rig.rain.selectedCell = rows[1].id
        let track = try #require(rig.rain.tracks.first { $0.id == rig.rain.selectedCell })
        #expect(track.newest.centroid.distance(to: rows[1].coordinate) < 1)
        // The selection follows the cell when the frames are tracked again.
        rig.rain.retrack()
        #expect(rig.rain.selectedCell == rows[1].id)
    }

    // Scenario: live-rain: Leaving the Radar tab
    @Test("Leaving the Radar tab")
    func leavingTheRadarTab() async {
        let rig = await Self.rig()
        await Self.openLive(rig)
        let count = rig.box.requested.count
        rig.rain.setOnScreen(false)
        rig.clock.set(ForecastControllerTests.monday(8, 30))
        await rig.rain.step()
        #expect(!rig.rain.wantsRain)
        #expect(rig.box.requested.count == count)
    }

    // Scenario: live-rain: App in the background with Live radar open
    @Test("App in the background with Live radar open")
    func appInTheBackgroundWithLiveRadarOpen() async {
        let rig = await Self.rig()
        await Self.openLive(rig)
        let count = rig.box.requested.count
        rig.rain.setActive(false)
        rig.clock.set(ForecastControllerTests.monday(8, 30))
        await rig.rain.step()
        #expect(rig.box.requested.count == count)
        rig.rain.setActive(true)
        await rig.rain.step()
        #expect(rig.box.requested.count > count)
    }

    // Scenario: live-rain: Watching for newer frames
    @Test("Watching for newer frames")
    func watchingForNewerFrames() async {
        let rig = await Self.rig()
        await Self.openLive(rig)
        func listings() -> Int { rig.box.requested.filter { !RainFixture.isTile($0) }.count }
        #expect(listings() == 1)
        for (minute, expected) in [(18, 1), (20, 1), (21, 2), (25, 2), (26, 3)] {
            rig.clock.set(ForecastControllerTests.monday(8, minute))
            await rig.rain.step()
            #expect(listings() == expected, "at 8:\(minute)")
        }
        #expect(rig.rain.drawnFrame == ForecastControllerTests.monday(8, 20))
    }

    // Scenario: live-rain: Background refresh without rain
    @Test("Background refresh without rain")
    func backgroundRefreshWithoutRain() async {
        let rig = await Self.rig()
        rig.rain.setMode(.live)
        rig.rain.setActive(false)
        _ = await rig.forecast.backgroundEvaluation()
        await rig.rain.step()
        #expect(rig.box.requested.isEmpty)
    }

    // Scenario: live-rain: Back to Radar within a frame
    @Test("Back to Radar within a frame")
    func backToRadarWithinAFrame() async {
        let rig = await Self.rig()
        await Self.openLive(rig)
        let frame = rig.rain.drawnFrame
        let tiles = rig.box.tileRequests.count
        rig.rain.setOnScreen(false)
        rig.clock.set(ForecastControllerTests.monday(8, 18))
        rig.rain.setOnScreen(true)
        await rig.rain.step()
        #expect(rig.rain.drawnFrame == frame)
        #expect(rig.box.tileRequests.count == tiles)
    }

    // Scenario: live-rain: Credit follows the rain service
    @Test("Credit follows the rain service")
    func creditFollowsTheRainService() async {
        let rig = await Self.rig()
        await Self.openLive(rig)
        #expect(rig.rain.content?.credit == RainService.iem.credit)
        rig.box.last.setHealth(.status(503), for: .iem)
        rig.box.last.setHealth(.status(503), for: .geomet)
        rig.clock.set(ForecastControllerTests.monday(8, 22))
        await rig.rain.step()
        #expect(rig.rain.content?.credit == "Radar: NOAA National Weather Service (MRMS)")
        #expect(rig.rain.listing?.service == .mrms)
    }

    // Scenario: live-rain: Rain tiles failing
    @Test("Rain tiles failing")
    func rainTilesFailing() async {
        let rig = await Self.rig(.iemTilesDown)
        await Self.openLive(rig)
        #expect(rig.rain.listing?.service == .iem)
        // The next step doesn't wait for the 5-minute check: it moves on straight away.
        await rig.rain.step()
        #expect(rig.rain.listing?.service != .iem)
        #expect(rig.rain.drawnFrame != nil)
        #expect(rig.rain.content?.noData == nil)
        #expect(rig.rain.content?.credit != RainService.iem.credit)
    }

    // Scenario: live-rain: Every rain service failing
    @Test("Every rain service failing, checked again within 2 minutes")
    func everyRainServiceFailingIsCheckedSoon() async {
        let rig = await Self.rig()
        rig.rain.setOnScreen(true)
        rig.rain.setMode(.live)
        await rig.rain.step()
        for service in RainService.allCases { rig.box.last.setHealth(.status(500), for: service) }
        rig.clock.set(ForecastControllerTests.monday(8, 22))
        await rig.rain.step()
        #expect(rig.rain.check == .failing)
        #expect(rig.rain.checkInterval <= 2.5 * 60)
        for service in RainService.allCases { rig.box.last.setHealth(.up(newestAge: 5 * 60), for: service) }
        rig.clock.set(ForecastControllerTests.monday(8, 22).addingTimeInterval(rig.rain.checkInterval))
        await rig.rain.step()
        #expect(rig.rain.listing?.service == .iem)
        if case .frames = rig.rain.check {
        } else {
            Issue.record("expected frames, got \(String(describing: rig.rain.check))")
        }
    }

    // Scenario: live-rain: No rain, no rain credit
    @Test("No rain, no rain credit")
    func noRainNoRainCredit() async {
        let rig = await Self.rig()
        rig.rain.setMode(.glance)
        rig.rain.setOnScreen(true)
        await rig.rain.step()
        #expect(rig.rain.content?.credit == nil)
        let unavailable = await Self.rig(.unavailable)
        await Self.openLive(unavailable)
        #expect(unavailable.rain.content?.noData != nil)
        #expect(unavailable.rain.content?.credit == nil)
    }

    // Scenario: live-rain: Rain over a Ride area
    @Test("Rain over a Ride area")
    func rainOverARideArea() async throws {
        let rig = await Self.rig()
        let before = try #require(rig.forecast.radar)
        await Self.openLive(rig)
        // The fixture's second heavy cell sits in the northeast area.
        let heavyNortheast = rig.rain.tracks.first { track in
            SampleLayout.nearestPosition(to: track.newest.centroid, among: rig.forecast.radarPoints)
                == .ring(.ne, .outer)
        }
        #expect(heavyNortheast?.newest.strength == .heavy)
        let after = try #require(rig.forecast.radar)
        #expect(after == before)
        #expect(after.hours[0].areas.first { $0.position == .ring(.ne, .outer) }?.verdict == .ride)
    }

    // Scenario: live-rain: Areas work with every rain service down
    @Test("Areas work with every rain service down")
    func areasWorkWithEveryRainServiceDown() async throws {
        let rig = await Self.rig(.offline)
        let before = try #require(rig.forecast.radar)
        await Self.openLive(rig)
        #expect(rig.rain.content?.noData?.title == "No connection")
        #expect(rig.forecast.radar == before)
        #expect(before.hours[0].areas.allSatisfy { $0.verdict == .ride })
    }
}

struct RainFetcherTests {
    // Scenario: app-platform: What a radar service receives
    @Test("What a radar service receives")
    func whatARadarServiceReceives() throws {
        let tile = TileID(z: 8, x: 53, y: 97)
        let frame = Date(timeIntervalSince1970: 1_796_610_000)
        for service in RainService.allCases {
            for url in [service.listingURL(), service.tileURL(tile, frame: frame)] {
                let request = URLSessionRainFetcher.request(for: url)
                #expect(!request.httpShouldHandleCookies)
                #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
                #expect(request.allHTTPHeaderFields?.isEmpty ?? true)
                #expect(url.host() == service.host)
                #expect(url.user == nil && url.password == nil)
            }
        }
        let configuration = URLSessionRainFetcher.session.configuration
        #expect(configuration.httpCookieStorage == nil)
        #expect(!configuration.httpShouldSetCookies)
        #expect(configuration.httpCookieAcceptPolicy == .never)
        #expect(configuration.urlCache == nil)
        let headers = try #require(configuration.httpAdditionalHeaders as? [String: String])
        #expect(Set(headers.keys) == ["User-Agent"])
        #expect(headers["User-Agent"]?.hasPrefix("RideOrNah/") == true)
        #expect(headers["User-Agent"]?.contains("fit-it-foley.github.io/RideOrNah") == true)
    }
}
