import Foundation
import LiveRain
import RiderSettings
import Testing
import WeatherData

@testable import Presentation

/// Live radar over the rain fixtures, at Denver on Monday 8 June 2026, 08:20 local.
struct RainScene {
    static let denver = GeoCoordinate(latitude: 39.74, longitude: -104.99)
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Denver")!
        return calendar
    }()

    static func at(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 6, day: 8, hour: hour, minute: minute))!
    }

    final class Clock: @unchecked Sendable {
        let lock = NSLock()
        var date: Date
        init(_ date: Date) { self.date = date }
        var now: Date { lock.withLock { date } }
    }

    var scenario = RainFixture.Scenario.storm
    var now = RainScene.at(8, 20)
    var units = UnitSystem.imperial
    var radius = RadiusPreset.km40
    /// How many of the newest stops to load (7 is the last 30 minutes, as storm paths do).
    var loaded = 7

    var formatter: DisplayFormatter { DisplayFormatter(units: units, calendar: Self.calendar) }

    /// Checks, loads the frames and tracks the cells, as the app's controller does.
    func input() async -> LiveRadarInput {
        let clock = Clock(now)
        let fixture = RainFixture(scenario: scenario, center: Self.denver, clock: { clock.now })
        let loader = RainLoader(
            fetcher: fixture,
            cache: RainTileCache(
                directory: FileManager.default.temporaryDirectory.appending(path: "LiveRadar-\(UUID().uuidString)")),
            budget: RainTileBudget(suiteName: "live-radar-\(UUID().uuidString)"), calendar: Self.calendar,
            clock: { clock.now }, coverage: fixture.coverage)
        let check = await loader.check(at: Self.denver)
        var input = LiveRadarInput(check: check, listing: nil, location: Self.denver, radius: radius, now: now)
        guard case .frames(let listing, _) = check else { return input }
        input.listing = listing
        let tiles = WebMercator.tiles(
            covering: Self.denver, radius: LiveRadarPresenter.reach(radius) * 1.1,
            zoom: WebMercator.zoom(forRadius: radius.metres))
        var frames: [(time: Date, cells: [StormCell])] = []
        for stop in listing.stops(every: RainListing.frameInterval).suffix(loaded) {
            guard let frame = stop.frame else { continue }
            let load = await loader.tiles(tiles, frame: frame, service: listing.service)
            let mosaic = RainMosaic(tiles: Array(load.tiles.values))
            input.mosaics[frame] = mosaic
            frames.append((frame, StormCells.find(in: mosaic)))
        }
        input.tracks = StormTracker.track(frames)
        return input
    }

    func content(_ change: (inout LiveRadarInput) -> Void = { _ in }) async -> LiveRadarContent {
        var input = await input()
        change(&input)
        return LiveRadarPresenter(formatter: formatter).content(input)
    }
}

struct LiveRadarTests {
    // Scenario: live-rain: Rain near you
    @Test("Rain near you")
    func rainNearYou() async throws {
        let content = await RainScene().content()
        #expect(content.answer.text == "Light rain here. Heavy 13 mi NW, moving east.")
        #expect(content.answer.highlight == "Heavy 13 mi NW")
        let row = try #require(content.rows.first)
        #expect(row.title == "Heavy rain · 13 mi NW")
        #expect(row.detail == "Moving east at 15 mph")
        #expect(row.hasPath)
        #expect(content.summary == "Here: light rain")
        #expect(content.eyebrow == "Latest · observed 8:15 AM")
    }

    // Scenario: live-rain: Near you in metric
    @Test("Near you in metric")
    func nearYouInMetric() async throws {
        var scene = RainScene()
        scene.units = .metric
        let row = try #require(await scene.content().rows.first)
        #expect(row.title == "Heavy rain · 21 km NW")
        #expect(row.detail == "Moving east at 25 km/h")
    }

    @Test func placeNamesJoinTheRow() async throws {
        let content = await RainScene().content { input in
            input.placeNames = Dictionary(uniqueKeysWithValues: input.tracks.map { ($0.id, "Boulder") })
        }
        #expect(content.rows.first?.title == "Heavy rain · 13 mi NW, Boulder")
    }

    // Scenario: live-rain: Dry near you
    @Test("Dry near you")
    func dryNearYou() async {
        var scene = RainScene()
        scene.scenario = .dry
        let content = await scene.content()
        #expect(content.answer.text == "No rain within 25 mi.")
        #expect(content.rows.isEmpty)
        #expect(content.emptyNearYou == "No rain near you")
        #expect(content.showsNearYou)
    }

    // Scenario: live-rain: Only light rain nearby
    @Test("Only light rain nearby")
    func onlyLightRainNearby() async {
        var scene = RainScene()
        scene.scenario = .lightOnly
        let content = await scene.content()
        #expect(content.answer.text == "No rain here. Light rain 8 mi S.")
        #expect(content.rows.isEmpty)
    }

    // Scenario: live-rain: Moving back half an hour
    @Test("Moving back half an hour")
    func movingBackHalfAnHour() async {
        var scene = RainScene()
        scene.loaded = 13
        let content = await scene.content { $0.stopIndex = 2 }
        let stop = content.stops[2]
        #expect(stop.tick == "−30")
        #expect(stop.frame == RainScene.at(7, 45))
        #expect(stop.timeLabel == "7:45 AM")
        #expect(stop.note == "Observed 35 min ago")
        #expect(stop.spoken == "7:45 AM, 35 minutes ago")
        #expect(content.frame == RainScene.at(7, 45))
        #expect(content.stops[0].tick == "−60m" && content.stops[4].tick == "Latest")
    }

    @Test func fifteenMinuteStepsAreTheDefault() async {
        let content = await RainScene().content()
        #expect(content.stops.map(\.tick) == ["−60m", "−45", "−30", "−15", "Latest"])
        #expect(
            content.stops.map(\.frame) == [
                RainScene.at(7, 15), RainScene.at(7, 30), RainScene.at(7, 45), RainScene.at(8, 0), RainScene.at(8, 15),
            ])
        #expect(LiveRadarPresenter.latestIndex(.minutes15) == 4)
    }

    // Scenario: live-rain: Half-hour radar steps
    @Test("Half-hour radar steps")
    func halfHourRadarSteps() async {
        let content = await RainScene().content { $0.step = .minutes30 }
        #expect(content.stops.map(\.tick) == ["−60m", "−30", "Latest"])
        #expect(content.stops.map(\.frame) == [RainScene.at(7, 15), RainScene.at(7, 45), RainScene.at(8, 15)])
        #expect(content.frame == RainScene.at(8, 15))
    }

    // Scenario: live-rain: Hourly radar steps
    @Test("Hourly radar steps, on the timeline")
    func hourlyRadarStepsOnTheTimeline() async {
        let content = await RainScene().content { $0.step = .hour }
        #expect(content.stops.map(\.tick) == ["−60m", "Latest"])
        #expect(content.stops.map(\.frame) == [RainScene.at(7, 15), RainScene.at(8, 15)])
        #expect(content.stops[1].spoken == "8:15 AM, 5 minutes ago, latest")
    }

    @Test func stepsWithoutRadarKeepTheirTicks() async {
        var scene = RainScene()
        scene.scenario = .offline
        let content = await scene.content { $0.step = .minutes30 }
        #expect(content.stops.map(\.tick) == ["−60m", "−30", "Latest"])
        #expect(content.stops.allSatisfy { $0.frame == nil })
    }

    @Test func aStopNotYetLoadedDrawsNothing() async {
        let content = await RainScene().content { $0.stopIndex = 0 }
        #expect(content.frame == nil)
        #expect(content.stops[0].band == nil)
        #expect(content.stops[4].band == 6)
    }

    // Scenario: live-rain: Old rain frame
    @Test("Old rain frame")
    func oldRainFrame() async {
        var scene = RainScene()
        scene.scenario = .old
        let content = await scene.content()
        #expect(content.status == "45 min old. Rain may have moved.")
        #expect(content.frame == RainScene.at(7, 35))
        #expect(content.stops[4].note == "Observed 45 min ago · latest")
    }

    // Scenario: live-rain: Rain offline with a recent frame
    @Test("Rain offline with a recent frame")
    func rainOfflineWithARecentFrame() async {
        let presenter = LiveRadarPresenter(formatter: RainScene().formatter)
        var input = await RainScene().input()
        input.check = .offline
        input.now = RainScene.at(8, 45)
        #expect(presenter.content(input).status == nil)
        #expect(presenter.content(input).frame == RainScene.at(8, 15))
        input.now = RainScene.at(8, 46)
        let content = presenter.content(input)
        #expect(content.status == "31 min old. Rain may have moved.")
        #expect(content.frame == RainScene.at(8, 15))
        #expect(content.eyebrow == "Latest · observed 8:15 AM")
    }

    // Scenario: live-rain: Rain frame too old to show
    @Test("Rain frame too old to show")
    func rainFrameTooOldToShow() async {
        var input = await RainScene().input()
        input.check = .offline
        input.now = RainScene.at(10, 25)
        let content = LiveRadarPresenter(formatter: RainScene().formatter).content(input)
        #expect(content.frame == nil)
        #expect(content.noData?.title == "No connection")
        #expect(content.answer.text == "No connection. The ride areas still work.")
        #expect(!content.isPlayable)
        #expect(content.credit == nil)
        #expect(!content.showsNearYou)
    }

    // Scenario: live-rain: Every rain service failing
    @Test("Every rain service failing, in words")
    func everyRainServiceFailingInWords() {
        let input = LiveRadarInput(
            check: .failing, listing: nil, location: RainScene.denver, radius: .km40, now: RainScene.at(8, 20))
        let content = LiveRadarPresenter(formatter: RainScene().formatter).content(input)
        #expect(content.answer.text == "The radar isn't loading right now. The ride areas still work.")
        #expect(content.noData?.title == "Radar not loading")
        #expect(content.frame == nil && content.credit == nil)
    }

    // Scenario: live-rain: Live radar outside North America
    // Scenario: live-rain: Unavailable radar read aloud
    @Test("Unavailable radar read aloud")
    func unavailableRadarReadAloud() {
        let input = LiveRadarInput(
            check: .notCovered, listing: nil, location: GeoCoordinate(latitude: 51.51, longitude: -0.13), radius: .km40,
            now: RainScene.at(8, 20))
        let content = LiveRadarPresenter(formatter: RainScene().formatter).content(input)
        #expect(content.spoken == "Live radar isn't available here. The ride areas still work.")
        #expect(content.noData?.title == "Not available here")
        #expect(content.noData?.body == "Live radar covers the US, Puerto Rico, the US Virgin Islands and Canada.")
        #expect(!content.showsNearYou && content.credit == nil && !content.isPlayable)
    }

    // Scenario: live-rain: Near you without radar
    @Test("Near you without radar, in content")
    func nearYouWithoutRadarInContent() async {
        var scene = RainScene()
        scene.scenario = .offline
        let content = await scene.content()
        #expect(!content.showsNearYou)
        #expect(content.rows.isEmpty && content.emptyNearYou == nil)
    }

    @Test func theDailyLimitPausesLiveRadar() async {
        let content = await RainScene().content { $0.budgetSpent = true }
        #expect(content.status == "Paused until tomorrow. Daily radar limit reached.")
        #expect(content.frame != nil)
    }

    // Scenario: live-rain: What each strength means
    @Test("What each strength means")
    func whatEachStrengthMeans() {
        let key = LiveRadarPresenter(formatter: RainScene().formatter).key
        #expect(key.rows.map(\.strength) == [.light, .moderate, .heavy, .extreme])
        #expect(key.rows[0].meaning == "Wet roads. Brake early and stay off the paint.")
        #expect(key.rows[1].meaning == "Spray and a fogging visor. Slow down, lights on.")
        #expect(key.rows[2].meaning == "Standing water and almost no visibility. Pull over.")
        #expect(key.rows[3].meaning == "Hail is likely. Get under cover.")
        #expect(key.stormPath.contains("estimate"))
        #expect(key.edges == ["0.03", "0.1", "0.5", "2", "8+"] && key.unit == "in/h")
    }

    // Scenario: live-rain: Iowa Environmental Mesonet credit
    @Test("Iowa Environmental Mesonet credit")
    func iowaEnvironmentalMesonetCredit() async {
        let content = await RainScene().content()
        #expect(content.service == .iem)
        #expect(content.credit == "Radar: NOAA NEXRAD via the Iowa Environmental Mesonet, Iowa State University")
        #expect(content.creditLink == nil)
    }

    // Scenario: live-rain: Environment Canada credit
    @Test("Environment Canada credit")
    func environmentCanadaCredit() async {
        let content = await RainScene().content { input in
            input.listing?.service = .geomet
        }
        #expect(
            content.credit
                == "Contains information licenced under the Data Server End-use Licence of Environment and Climate Change Canada."
        )
        #expect(content.creditLink?.absoluteString == "https://eccc-msc.github.io/open-data/licence/readme_en/")
    }

    // Scenario: live-rain: Live radar timeline read aloud
    @Test("Live radar timeline read aloud")
    func liveRadarTimelineReadAloud() async {
        let content = await RainScene().content()
        #expect(content.stops[4].spoken == "8:15 AM, 5 minutes ago, latest")
        #expect(content.stops[4].note == "Observed 5 min ago · latest")
    }

    // Scenario: live-rain: Storm cell read aloud
    @Test("Storm cell read aloud")
    func stormCellReadAloud() async throws {
        let row = try #require(await RainScene().content().rows.first)
        #expect(
            row.spoken
                == "Heavy rain, 13 miles northwest, moving east at 15 miles per hour. Storm path shown, an estimate.")
    }
}

struct RadarPlaybackTests {
    // Scenario: ride-radar: Playing the day
    @Test("Playing the day")
    func playingTheDay() {
        var scene = Scene()
        scene.now = Scene.at(8, 20)
        let radar = scene.radar
        var playback = RadarPlayback()
        var index = playback.play(from: radar.openingIndex, count: radar.hours.count)
        #expect(playback.isPlaying)
        #expect(radar.hours[index].label == "8 AM")
        index = playback.nextHour(after: index, count: radar.hours.count)
        #expect(radar.hours[index].label == "9 AM")
        #expect(radar.hours[index].areas.count == 9)
        index = playback.nextHour(after: index, count: radar.hours.count)
        #expect(radar.hours[index].label == "10 AM")
        #expect(radar.hours[index].areas.allSatisfy { $0.spoken.hasPrefix("\($0.name), 10 AM") })
    }

    // Scenario: ride-radar: Play wraps to the first hour
    @Test("Play wraps to the first hour")
    func playWrapsToTheFirstHour() {
        var playback = RadarPlayback()
        _ = playback.play(from: 3, count: 16)
        #expect(playback.nextHour(after: 15, count: 16) == 0)
        // Pressing Play on the last hour starts from the first.
        #expect(playback.play(from: 15, count: 16) == 0)
    }

    // Scenario: ride-radar: Selecting an hour stops playback
    @Test("Selecting an hour stops playback")
    func selectingAnHourStopsPlayback() {
        var playback = RadarPlayback()
        _ = playback.play(from: 0, count: 16)
        playback.stop()
        #expect(!playback.isPlaying)
    }

    @Test func theLoopHoldsOnTheNewestFrame() {
        var playback = RadarPlayback()
        #expect(playback.play(from: 12, count: 13) == 0)
        var index = 0
        var sequence: [Int] = []
        for _ in 0..<16 {
            index = playback.nextFrame(after: index, count: 13)
            sequence.append(index)
        }
        #expect(sequence == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 12, 12, 0, 1])
    }
}
