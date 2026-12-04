import Foundation
import Testing

@testable import WeatherData

/// Stopping early and resting a failing service, with exact request counts.
struct OutageTests {
    static let radius = 40_000.0

    func refresh(_ harness: StoreHarness, _ purpose: RefreshPurpose = .foreground) async -> ForecastSnapshot {
        await harness.store().snapshot(center: TestTime.newYork, radius: Self.radius, purpose: purpose)
    }

    /// Moves the harness clock from 06:00 to 09:00, where the scenarios start.
    func nineOClock(_ harness: StoreHarness) { harness.clock.advance(3 * 3600) }

    @Test func aRefreshSendsNoMoreThanTheBudgetLeft() async {
        let harness = StoreHarness()
        defer { harness.tearDown() }
        _ = harness.budget.reserve(146, now: harness.clock.now, calendar: TestTime.calendar)
        let snapshot = await refresh(harness)
        #expect(harness.provider.requestCount == 4)
        #expect(snapshot.networkRequests == 4)
        #expect(snapshot.outcome == .budgetLimited)
    }

    // Scenario: weather-data: Refresh stops at the first refusal
    @Test("Refresh stops at the first refusal")
    func refreshStopsAtTheFirstRefusal() async {
        let harness = StoreHarness()
        defer { harness.tearDown() }
        harness.provider.failEverything = .notAuthorized
        let snapshot = await refresh(harness)
        let sent = harness.provider.requestCount
        #expect((1...4).contains(sent))
        #expect(snapshot.networkRequests == sent)
        #expect(harness.budget.remaining(now: harness.clock.now, calendar: TestTime.calendar) == 150 - sent)
        #expect(snapshot.outcome == .notAuthorized)
        #expect(
            harness.rest.status(now: harness.clock.now)
                == .resting(until: harness.clock.now.addingTimeInterval(15 * 60), reason: .notAuthorized))
    }

    // Scenario: weather-data: One failed point after others arrive
    @Test("One failed point after others arrive")
    func oneFailedPointAfterOthersArrive() async {
        let harness = StoreHarness()
        defer { harness.tearDown() }
        // SW is the seventh point, so it starts only after three others have arrived.
        let southwest = harness.points().first { $0.position == .ring(.sw, .outer) }!
        harness.provider.failing = [southwest.coordinate: .serviceUnavailable]
        let snapshot = await refresh(harness)
        #expect(harness.provider.requestCount == 9)
        #expect(snapshot.outcome == .partial(failed: [.ring(.sw, .outer)]))
        #expect(harness.rest.status(now: harness.clock.now) == .ready)
    }

    // Scenario: weather-data: Offline doesn't start a rest
    @Test("Offline doesn't start a rest")
    func offlineDoesNotStartARest() async {
        let harness = StoreHarness()
        defer { harness.tearDown() }
        harness.provider.failEverything = .offline
        let offline = await refresh(harness)
        let sent = harness.provider.requestCount
        #expect((1...4).contains(sent))
        #expect(offline.outcome == .offline)
        #expect(harness.rest.status(now: harness.clock.now) == .ready)

        harness.provider.failEverything = nil
        harness.clock.advance(60)
        let online = await refresh(harness)
        #expect(harness.provider.requestCount == sent + 9)
        #expect(online.outcome == .complete)
    }

    // Scenario: weather-data: Rest grows while failures continue
    @Test("Rest grows while failures continue")
    func restGrowsWhileFailuresContinue() async {
        let harness = StoreHarness()
        defer { harness.tearDown() }
        nineOClock(harness)
        harness.provider.failEverything = .serviceUnavailable
        _ = await refresh(harness)
        let first = harness.provider.requestCount
        #expect(
            harness.rest.status(now: harness.clock.now)
                == .resting(until: harness.clock.now.addingTimeInterval(15 * 60), reason: .serviceUnavailable))

        harness.clock.advance(20 * 60)
        let snapshot = await refresh(harness)
        #expect(harness.provider.requestCount == first + 1)
        #expect(snapshot.outcome == .serviceUnavailable)
        #expect(
            harness.rest.status(now: harness.clock.now)
                == .resting(until: harness.clock.now.addingTimeInterval(30 * 60), reason: .serviceUnavailable))
    }

    // Scenario: weather-data: Try again during a rest
    @Test("Try again during a rest")
    func tryAgainDuringARest() async {
        let harness = StoreHarness()
        defer { harness.tearDown() }
        nineOClock(harness)
        harness.provider.failEverything = .serviceUnavailable
        _ = await refresh(harness)
        let before = harness.provider.requestCount

        harness.provider.failEverything = nil
        harness.clock.advance(5 * 60)
        let automatic = await refresh(harness)
        #expect(harness.provider.requestCount == before)
        #expect(automatic.outcome == .serviceUnavailable)

        let manual = await refresh(harness, .manual)
        let center = harness.points()[0].coordinate.key
        let events = Array(harness.provider.events.dropFirst(2 * before))
        #expect(events.prefix(2) == ["start \(center)", "end \(center)"])
        #expect(harness.provider.requestCount == before + 9)
        #expect(manual.outcome == .complete)
        #expect(harness.rest.status(now: harness.clock.now) == .ready)
    }

    // Scenario: weather-data: A day of refusals
    @Test("A day of refusals")
    func aDayOfRefusals() async {
        let harness = StoreHarness()
        defer { harness.tearDown() }
        // From 06:00 to midnight, then every 5 minutes for 24 hours.
        harness.clock.advance(18 * 3600)
        harness.provider.failEverything = .notAuthorized
        var quiet: [ForecastOutcome] = []
        for _ in 0..<(24 * 12) {
            let snapshot = await refresh(harness)
            if snapshot.networkRequests == 0 { quiet.append(snapshot.outcome) }
            harness.clock.advance(5 * 60)
        }
        // Up to 4 at midnight, then one at each rest's end: 00:15, 00:45, 01:45, then every 2 hours to 23:45.
        #expect((15...20).contains(harness.provider.requestCount))
        #expect(!quiet.isEmpty)
        #expect(quiet.allSatisfy { $0 == .notAuthorized })
    }
}
