import Foundation
import WeatherData

@testable import LiveRain

/// A clock tests can move.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date
    init(_ date: Date) { current = date }
    var now: Date { lock.withLock { current } }
    func set(_ date: Date) { lock.withLock { current = date } }
    func advance(minutes: Double) { lock.withLock { current = current.addingTimeInterval(minutes * 60) } }
    var function: @Sendable () -> Date { { self.now } }
}

enum Places {
    static let denver = GeoCoordinate(latitude: 39.74, longitude: -104.99)
    static let toronto = GeoCoordinate(latitude: 43.65, longitude: -79.38)
    static let anchorage = GeoCoordinate(latitude: 61.22, longitude: -149.90)
    static let london = GeoCoordinate(latitude: 51.51, longitude: -0.13)
    static let honolulu = GeoCoordinate(latitude: 21.31, longitude: -157.86)
    static let sanJuan = GeoCoordinate(latitude: 18.47, longitude: -66.11)
    static let seattle = GeoCoordinate(latitude: 47.61, longitude: -122.33)
    static let vancouver = GeoCoordinate(latitude: 49.28, longitude: -123.12)
    static let montreal = GeoCoordinate(latitude: 45.50, longitude: -73.57)
    static let buffalo = GeoCoordinate(latitude: 42.89, longitude: -78.88)
    static let mexicoCity = GeoCoordinate(latitude: 19.43, longitude: -99.13)
}

enum Times {
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// Monday 8 June 2026 at a UTC time.
    static func at(_ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 6, day: 8, hour: hour, minute: minute, second: second))!
    }
}

/// A loader over a fixture, with its own cache and budget.
struct Rig {
    let clock: TestClock
    let fixture: RainFixture
    let cache: RainTileCache
    let budget: RainTileBudget
    let loader: RainLoader

    init(
        _ scenario: RainFixture.Scenario = .storm, at location: GeoCoordinate = Places.denver,
        now: Date = Times.at(14, 20), budgetLimit: Int = RainTileBudget.dailyLimit
    ) {
        clock = TestClock(now)
        fixture = RainFixture(scenario: scenario, center: location, clock: clock.function)
        cache = RainTileCache(
            directory: FileManager.default.temporaryDirectory.appending(path: "RainTests-\(UUID().uuidString)"))
        budget = RainTileBudget(suiteName: "rain-tests-\(UUID().uuidString)", limit: budgetLimit)
        loader = RainLoader(
            fetcher: fixture, cache: cache, budget: budget, calendar: Times.utc, clock: clock.function,
            coverage: fixture.coverage)
    }

    /// The tiles the Radar would load around `location` at the default 40 km radius.
    static func tiles(around location: GeoCoordinate = Places.denver, radius: Double = 40_000) -> [TileID] {
        WebMercator.tiles(
            covering: location, radius: radius * 1.1, zoom: WebMercator.zoom(forRadius: radius))
    }
}
