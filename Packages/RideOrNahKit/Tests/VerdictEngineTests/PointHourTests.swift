import Foundation
import Testing

@testable import VerdictEngine

/// One sample point's verdict for one hour, as the radar shows it.
struct PointHourTests {
    static func grid(_ fixture: Fixture, hours: [Int], day: Int = 0) -> PointHourGrid {
        VerdictEngine.pointHours(hours.map { Fixture.at(day: day, $0) }, in: fixture.input)
    }

    // Scenario: ride-verdict: One point's hour
    @Test("One point's hour")
    func onePointsHour() {
        var fixture = Fixture(positions: Fixture.radius)
        fixture.weather = { hour, position in
            guard Fixture.isHour(hour.start, 17) else { return }
            hour.precipitationChance = position == .ring(.w, .outer) ? 0.7 : 0.1
        }
        let grid = Self.grid(fixture, hours: [17])
        let west = grid.point(.ring(.w, .outer), at: Fixture.at(17))
        #expect(west?.verdict == .nah)
        #expect(west?.breaches.map(\.factor) == [.precipitationChance])
        #expect(grid.point(.center, at: Fixture.at(17))?.verdict == .ride)
        #expect(grid.point(.center, at: Fixture.at(17))?.breaches == [])
    }

    // Scenario: ride-verdict: Wet roads at one point
    @Test("Wet roads at one point")
    func wetRoadsAtOnePoint() {
        var fixture = Fixture(positions: Fixture.radius)
        fixture.weather = { hour, position in
            if position == .ring(.n, .outer) && Fixture.isHour(hour.start, 13) { hour.precipitationIntensity = 0.5 }
        }
        let grid = Self.grid(fixture, hours: [15, 16])
        let northAt3 = grid.point(.ring(.n, .outer), at: Fixture.at(15))
        #expect(northAt3?.verdict == .maybe)
        #expect(northAt3?.breaches.map(\.factor) == [.wetRoads])
        #expect(grid.point(.ring(.n, .outer), at: Fixture.at(16))?.verdict == .ride)
        #expect(grid.point(.ring(.s, .outer), at: Fixture.at(15))?.verdict == .ride)
    }

    // Scenario: ride-verdict: Point without data for an hour
    @Test("Point without data for an hour")
    func pointWithoutDataForAnHour() {
        var fixture = Fixture(positions: Fixture.radius)
        fixture.weather = { hour, position in
            if position == .ring(.e, .outer) && Fixture.isHour(hour.start, 17) { hour.temperature = nil }
        }
        let east = Self.grid(fixture, hours: [17]).point(.ring(.e, .outer), at: Fixture.at(17))
        #expect(east?.verdict == .unknown)
        #expect(east?.unknownReason == .missingData)
    }

    // Scenario: ride-verdict: Alert at a point without data
    @Test("Alert at a point without data")
    func alertAtAPointWithoutData() {
        var fixture = Fixture(positions: Fixture.radius)
        fixture.weather = { hour, position in
            if position == .ring(.e, .outer) && Fixture.isHour(hour.start, 17) { hour.temperature = nil }
        }
        fixture.alerts = [
            AlertInfo(
                name: "Severe Thunderstorm Warning", severity: .severe, positions: [.ring(.e, .outer)],
                active: DateInterval(start: Fixture.at(17), end: Fixture.at(18)))
        ]
        let east = Self.grid(fixture, hours: [17]).point(.ring(.e, .outer), at: Fixture.at(17))
        #expect(east?.verdict == .nah)
        #expect(east?.breaches.map(\.factor) == [.alert])
    }

    // Scenario: ride-verdict: Hour outside the ride windows
    @Test("Hour outside the ride windows")
    func hourOutsideTheRideWindows() {
        var fixture = Fixture(positions: Fixture.radius)
        fixture.windows = [RideWindow(weekdays: Fixture.weekdays, from: (7, 0), to: (9, 0))]
        fixture.weather = { hour, position in
            if position == .center && Fixture.isHour(hour.start, 20) { hour.windGust = Units.mph(45) }
        }
        let center = Self.grid(fixture, hours: [20]).point(.center, at: Fixture.at(20))
        #expect(center?.verdict == .nah)
        #expect(center?.breaches.map(\.factor) == [.gusts])
        #expect(fixture.today.verdict == .ride)
    }

    @Test("A forecast too old for today still serves tomorrow, until it's a day old")
    func freshnessPerHour() {
        var fixture = Fixture(positions: Fixture.radius)
        fixture.now = Fixture.at(19)
        fixture.fetchedAt = Fixture.at(6)
        let today = Self.grid(fixture, hours: [20]).point(.center, at: Fixture.at(20))
        #expect(today?.verdict == .unknown)
        #expect(today?.unknownReason == .forecastTooOld)
        #expect(Self.grid(fixture, hours: [8], day: 1).point(.center, at: Fixture.at(day: 1, 8))?.verdict == .ride)

        fixture.fetchedAt = Fixture.at(day: -1, 18)
        let tomorrow = Self.grid(fixture, hours: [8], day: 1).point(.center, at: Fixture.at(day: 1, 8))
        #expect(tomorrow?.verdict == .unknown)
        #expect(tomorrow?.unknownReason == .forecastTooOld)
    }

    @Test("A point whose request failed is listed and Unknown at every hour")
    func failedPoint() {
        var fixture = Fixture(positions: Fixture.radius)
        fixture.failed = [.ring(.sw, .outer)]
        let grid = Self.grid(fixture, hours: [8, 17])
        #expect(grid.failed == [.ring(.sw, .outer)])
        #expect(grid.positions.count == 9)
        #expect(grid.rows.allSatisfy { row in row.first { $0.position == .ring(.sw, .outer) }?.verdict == .unknown })
        #expect(grid.point(.ring(.s, .outer), at: Fixture.at(8))?.verdict == .ride)
    }
}
