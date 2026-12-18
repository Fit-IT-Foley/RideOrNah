import Foundation
import Testing

@testable import WeatherData

struct CadenceTests {
    let now = TestTime.morning
    func minutes(_ minutes: Double) -> Date { now.addingTimeInterval(minutes * 60) }

    @Test func intervalMatchesTheForegroundReuseInterval() {
        #expect(ForegroundCadence.interval == 30 * 60)
        #expect(RefreshPurpose.foreground.reuseInterval == 30 * 60)
    }

    @Test func dueThirtyMinutesAfterTheLastFetch() {
        let due = ForegroundCadence.nextRefresh(fetchedAt: now, lastAttempt: minutes(20), now: minutes(20))
        #expect(due == minutes(30))
    }

    @Test func dueAtOnceWhenTheForecastWentStaleWhileAway() {
        let due = ForegroundCadence.nextRefresh(fetchedAt: now, lastAttempt: now, now: minutes(120))
        #expect(due == minutes(30))
        #expect(due < minutes(120))
    }

    @Test func aFailedAttemptWaitsAnotherInterval() {
        // The 08:30 attempt brought nothing new (offline, resting or out of budget).
        let due = ForegroundCadence.nextRefresh(fetchedAt: now, lastAttempt: minutes(30), now: minutes(31))
        #expect(due == minutes(60))
    }

    @Test func withNoForecastTheIntervalRunsFromTheLastAttempt() {
        #expect(ForegroundCadence.nextRefresh(fetchedAt: nil, lastAttempt: now, now: minutes(5)) == minutes(30))
    }

    @Test func beforeAnyAttemptTheLaunchRefreshGoesFirst() {
        #expect(ForegroundCadence.nextRefresh(fetchedAt: nil, lastAttempt: nil, now: now) == minutes(30))
    }
}
