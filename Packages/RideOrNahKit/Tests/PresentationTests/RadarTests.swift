import Foundation
import RiderSettings
import Testing
import VerdictEngine

@testable import Presentation
@testable import WeatherData

extension Scene {
    var radar: RadarContent {
        RadarPresenter(formatter: formatter).content(
            outlook: outlook, snapshot: snapshot, place: place, profile: profile, radius: radius, now: now)
    }

    static let commute = [
        RideWindow(weekdays: [2, 3, 4, 5, 6], from: (7, 0), to: (9, 0)),
        RideWindow(weekdays: [2, 3, 4, 5, 6], from: (16, 0), to: (18, 0)),
    ]
    static let largeRadius: [SamplePosition] =
        [.center] + CompassDirection.allCases.flatMap { [.ring($0, .inner), .ring($0, .outer)] }
}

extension RadarContent {
    func hour(_ hour: Int) -> RadarHour { hours.first { Scene.hour($0.start) == hour }! }
}

extension RadarHour {
    func area(_ position: SamplePosition) -> RadarArea { areas.first { $0.position == position }! }
}

struct RadarTests {
    // Scenario: ride-radar: Ride window hours on the timeline
    @Test("Ride window hours on the timeline")
    func rideWindowHoursOnTheTimeline() {
        var scene = Scene()
        scene.now = Scene.at(6, 10)
        scene.profile.windows = Scene.commute
        let radar = scene.radar
        #expect(radar.hours.first.map { Scene.hour($0.start) } == 6)
        #expect(radar.hours.last.map { Scene.hour($0.start) } == 23)
        #expect(radar.hours.filter(\.inRideWindow).map { Scene.hour($0.start) } == [7, 8, 16, 17])
        #expect(radar.hour(16).note == "Ride window")
        #expect(radar.hour(21).afterSunset)
        #expect(radar.hour(21).note == "After sunset")
        #expect(radar.openingIndex == 0)
        #expect(radar.hours[0].heading == "6 AM · now")
    }

    // Scenario: ride-radar: Ride areas per hour
    @Test("Ride areas per hour")
    func rideAreasPerHour() {
        var scene = Scene()
        scene.now = Scene.at(8, 20)
        scene.weather = { hour, position in
            let south: Set<SamplePosition> = [.ring(.se, .outer), .ring(.s, .outer), .ring(.sw, .outer)]
            if Scene.hour(hour.start) == 8 && !south.contains(position) { hour.precipitationChance = 0.8 }
        }
        let radar = scene.radar
        #expect(radar.hours[0].rideCount == 3)
        #expect(radar.hours[0].countText == "3 of 9 areas Ride")
        #expect(radar.hour(12).rideCount == 9)
        #expect(radar.hours[0].spoken.hasSuffix("3 of 9 areas Ride"))
    }

    // Scenario: ride-radar: Timeline after the last ride
    @Test("Timeline after the last ride")
    func timelineAfterTheLastRide() {
        var scene = Scene()
        scene.now = Scene.at(19)
        scene.profile.windows = Scene.commute
        let radar = scene.radar
        #expect(radar.isTomorrow)
        #expect(radar.dayLabel == "Tomorrow, Tue 9 Jun")
        #expect(radar.dayNote == "Today's riding is over, so the radar shows tomorrow.")
        #expect(radar.hours.count == 24)
        #expect(Scene.calendar.isDate(radar.hours[0].start, inSameDayAs: Scene.at(day: 1, 0)))
        #expect(radar.hours[radar.openingIndex].start == Scene.at(day: 1, 7))
        #expect(radar.hours[radar.openingIndex].heading == "Tomorrow · 7 AM")
    }

    @Test func tomorrowWithoutWindowsOpensAtSunrise() {
        var scene = Scene()
        scene.now = Scene.at(21)
        scene.profile.windows = []
        let radar = scene.radar
        #expect(radar.dayNote == "There's no daylight left today, so the radar shows tomorrow.")
        #expect(radar.hours[radar.openingIndex].start == Scene.at(day: 1, 6))
    }

    // Scenario: ride-radar: Scrubbing to the evening commute
    @Test("Scrubbing to the evening commute")
    func scrubbingToTheEveningCommute() {
        var scene = Scene()
        scene.now = Scene.at(8, 20)
        scene.weather = { hour, position in
            if position == .ring(.w, .outer) && Scene.hour(hour.start) == 17 { hour.precipitationChance = 0.8 }
        }
        let snapshot = scene.snapshot
        let radar = scene.radar
        let five = radar.hour(17)
        #expect(five.area(.ring(.w, .outer)).verdict == .nah)
        #expect(five.areas.filter { $0.position != .ring(.w, .outer) }.allSatisfy { $0.verdict == .ride })
        // Every hour is built up front, so choosing one reads what's there and fetches nothing.
        #expect(radar.hours.allSatisfy { $0.areas.count == 9 })
        #expect(snapshot.networkRequests == 0)
    }

    // Scenario: ride-radar: Reasons for an area
    @Test("Reasons for an area")
    func reasonsForAnArea() {
        var scene = Scene()
        scene.now = Scene.at(8, 20)
        scene.units = .imperial
        scene.weather = { hour, position in
            if position == .ring(.w, .outer) && Scene.hour(hour.start) == 17 { hour.windGust = 42 * 0.44704 }
        }
        let west = scene.radar.hour(17).area(.ring(.w, .outer))
        #expect(west.name == "West")
        #expect(west.word == "NAH")
        #expect(west.reasons.map(\.title) == ["Gusts up to 42 mph"])
        #expect(west.reasons.map(\.limit) == ["(your limit 40 mph)"])
        #expect(scene.radar.hour(17).area(.center).note == "Nothing breaks your limits at 5 PM")
    }

    // Scenario: ride-radar: Nine areas at the default radius
    @Test("Nine areas at the default radius, as content")
    func nineAreasAtTheDefaultRadius() {
        let hour = Scene().radar.hours[0]
        #expect(hour.areas.map(\.label) == ["HERE", "N", "NE", "E", "SE", "S", "SW", "W", "NW"])
        #expect(hour.areas.map(\.name)[1] == "North")
    }

    // Scenario: ride-radar: Seventeen areas at a large radius
    @Test("Seventeen areas at a large radius, as content")
    func seventeenAreasAtALargeRadius() {
        var scene = Scene()
        scene.radius = .km160
        scene.positions = Scene.largeRadius
        let hour = scene.radar.hours[0]
        #expect(hour.areas.count == 17)
        #expect(hour.area(.ring(.n, .inner)).name == "North, 50 mi")
        #expect(hour.area(.ring(.n, .outer)).name == "North, 100 mi")
        #expect(hour.countText == "17 of 17 areas Ride")
    }

    // Scenario: ride-radar: Radar with a local radius
    @Test("Radar with a local radius")
    func radarWithALocalRadius() {
        var scene = Scene()
        scene.radius = .local
        scene.positions = [.center]
        let radar = scene.radar
        #expect(radar.isLocal)
        #expect(radar.hours[0].areas.map(\.position) == [.center])
        #expect(radar.hours[0].clear.text == "Clear here")
        #expect(radar.hours[0].countText == "Ride here")
    }

    // Scenario: ride-radar: Clear directions at an hour
    @Test("Clear directions at an hour")
    func clearDirectionsAtAnHour() {
        var scene = Scene()
        scene.now = Scene.at(8, 20)
        scene.weather = { hour, position in
            let north: Set<SamplePosition> = [.ring(.n, .outer), .ring(.ne, .outer), .ring(.nw, .outer)]
            if north.contains(position) && Scene.hour(hour.start) == 17 { hour.precipitationChance = 0.8 }
        }
        let five = scene.radar.hour(17)
        #expect(five.heading == "At 5 PM")
        #expect(five.clear.text == "Clear here and to the E, SE, S, SW and W")
        #expect(five.clear.highlight == "E, SE, S, SW and W")
        #expect(scene.radar.hour(12).clear.text == "Clear everywhere within 25 mi")
    }

    // Scenario: ride-radar: Clear directions at a large radius
    @Test("Clear directions at a large radius")
    func clearDirectionsAtALargeRadius() {
        var scene = Scene()
        scene.now = Scene.at(8, 20)
        scene.radius = .km160
        scene.positions = Scene.largeRadius
        scene.weather = { hour, position in
            if position == .ring(.n, .outer) && Scene.hour(hour.start) == 17 { hour.precipitationChance = 0.8 }
        }
        let five = scene.radar.hour(17)
        #expect(five.area(.ring(.n, .inner)).verdict == .ride)
        #expect(five.area(.ring(.n, .outer)).verdict == .nah)
        #expect(five.clear.text == "Clear here and to the NE, E, SE, S, SW, W and NW")
    }

    @Test func nowhereClear() {
        var scene = Scene()
        scene.weather = { hour, _ in hour.precipitationChance = 0.9 }
        #expect(scene.radar.hours[0].clear.text == "Nowhere within 25 mi is clear")
    }

    // Scenario: ride-radar: Area read aloud
    @Test("Area read aloud, as content")
    func areaReadAloud() {
        var scene = Scene()
        scene.now = Scene.at(8, 20)
        scene.weather = { hour, position in
            if position == .ring(.nw, .outer) && Scene.hour(hour.start) >= 18 { hour.precipitationChance = 0.8 }
        }
        let spoken = scene.radar.hour(18).area(.ring(.nw, .outer)).spoken
        #expect(spoken == "Northwest, 6 PM: Nah, 68°, Rain chance up to 80%")
    }

    // Scenario: ride-radar: Temperature on each area
    @Test("Temperature on each area")
    func temperatureOnEachArea() {
        var scene = Scene()
        scene.now = Scene.at(8, 20)
        scene.weather = { hour, position in
            if position == .ring(.w, .outer) && Scene.hour(hour.start) == 17 { hour.temperature = 8.3 }
        }
        let five = scene.radar.hour(17)
        #expect(five.area(.ring(.w, .outer)).temperature == "47°")
        #expect(five.areas.filter { $0.position != .ring(.w, .outer) }.allSatisfy { $0.temperature == "68°" })
        let west = five.area(.ring(.w, .outer)).spoken
        #expect(west.hasPrefix("West, 5 PM: ") && west.contains(", 47°"), "\(west)")
    }

    // Scenario: ride-radar: Temperature in metric
    @Test("Temperature in metric")
    func temperatureInMetric() {
        var scene = Scene()
        scene.units = .metric
        scene.weather = { hour, position in
            if position == .center { hour.temperature = 8.3 }
        }
        #expect(scene.radar.hours[0].area(.center).temperature == "8°")
    }

    // Scenario: ride-radar: Area without a temperature
    @Test("Area without a temperature")
    func areaWithoutATemperature() {
        var scene = Scene()
        scene.failed = [.ring(.n, .outer)]
        let north = scene.radar.hours[0].area(.ring(.n, .outer))
        #expect(north.temperature == nil)
        #expect(north.word == "CAN'T TELL")
    }

    // Scenario: ride-radar: Direction that failed to load
    @Test("Direction that failed to load")
    func directionThatFailedToLoad() {
        var scene = Scene()
        scene.failed = [.ring(.sw, .outer)]
        scene.outcome = .partial(failed: [.ring(.sw, .outer)])
        let radar = scene.radar
        #expect(radar.hours.allSatisfy { $0.area(.ring(.sw, .outer)).verdict == .unknown })
        #expect(radar.hours[0].area(.ring(.sw, .outer)).note == "Couldn't load this area")
        #expect(radar.notes.contains("Couldn't check the southwest"))
        #expect(radar.unknown == nil)
    }

    // Scenario: ride-radar: Radar with an outdated forecast
    @Test("Radar with an outdated forecast")
    func radarWithAnOutdatedForecast() {
        var scene = Scene()
        scene.now = Scene.at(19)
        scene.profile.windows = [RideWindow(weekdays: [2], from: (19, 0), to: (22, 0))]
        scene.fetchedAt = Scene.at(6)
        let radar = scene.radar
        #expect(radar.hours.allSatisfy { $0.areas.allSatisfy { $0.verdict == .unknown } })
        #expect(radar.unknown?.cause == .forecastTooOld)
        #expect(radar.unknown?.action == "Refresh")
        #expect(radar.hours[0].clear.text == "Can't tell right now")
    }

    @Test func olderForecastIsMarked() {
        var scene = Scene()
        scene.now = Scene.at(10)
        scene.fetchedAt = Scene.at(6)
        #expect(scene.radar.staleNote == "Based on an older forecast")
        #expect(scene.radar.freshness == "Home · Mon 8 Jun · Updated 4 hours ago")
    }

    // Scenario: ride-radar: Radar offline without a forecast
    @Test("Radar offline without a forecast")
    func radarOfflineWithoutAForecast() {
        let scene = Scene()
        var snapshot = scene.snapshot
        snapshot.samples = snapshot.samples.map { SampleForecast(position: $0.position, hours: []) }
        snapshot.fetchedAt = nil
        snapshot.outcome = .offline
        let radar = RadarPresenter(formatter: scene.formatter).content(
            outlook: nil, snapshot: snapshot, place: scene.place, profile: scene.profile, radius: scene.radius,
            now: scene.now)
        #expect(radar.hours.isEmpty)
        #expect(radar.unknown?.cause == .offline)
        #expect(radar.unknown?.title == "Can't check the weather offline")
    }

    @Test func budgetPausedIsNoted() {
        var scene = Scene()
        scene.outcome = .budgetLimited
        #expect(scene.radar.notes.contains("Refreshing is paused until tomorrow"))
    }
}
