import Foundation
import Testing

@testable import WeatherData

/// Rest lengths, their doubling and how they're shared.
struct RestTests {
    let suite = "rideornah-rest-\(UUID().uuidString)"
    let now = TestTime.morning

    func tearDown() { UserDefaults.standard.removePersistentDomain(forName: suite) }

    @Test func restsDoubleFrom15MinutesUpTo2Hours() {
        defer { tearDown() }
        let rest = ServiceRest(suiteName: suite)
        var lengths: [TimeInterval] = []
        for _ in 0..<5 {
            rest.recordFailure(.serviceUnavailable, now: now)
            guard case .resting(let until, .serviceUnavailable) = rest.status(now: now) else {
                Issue.record("not resting")
                return
            }
            lengths.append(until.timeIntervalSince(now))
        }
        #expect(lengths == [15, 30, 60, 120, 120].map { $0 * 60.0 })
    }

    @Test func aLaterRetryTimeWins() {
        defer { tearDown() }
        let rest = ServiceRest(suiteName: suite)
        let retry = now.addingTimeInterval(3 * 3600)
        rest.recordFailure(.notAuthorized, now: now, retryAfter: retry)
        #expect(rest.status(now: now) == .resting(until: retry, reason: .notAuthorized))
    }

    @Test func aRestEndsInAFirstRequestThenSuccessClearsIt() {
        defer { tearDown() }
        let rest = ServiceRest(suiteName: suite)
        rest.recordFailure(.serviceUnavailable, now: now)
        #expect(rest.status(now: now.addingTimeInterval(15 * 60)) == .probeFirst(reason: .serviceUnavailable))
        rest.recordSuccess()
        #expect(rest.status(now: now) == .ready)
        rest.recordFailure(.serviceUnavailable, now: now)
        #expect(rest.status(now: now) == .resting(until: now.addingTimeInterval(15 * 60), reason: .serviceUnavailable))
    }

    @Test func aRestMoreThanADayAheadIsOver() {
        defer { tearDown() }
        let rest = ServiceRest(suiteName: suite)
        rest.recordFailure(.serviceUnavailable, now: now)
        // The clock went back two days.
        #expect(rest.status(now: now.addingTimeInterval(-2 * 86_400)) == .probeFirst(reason: .serviceUnavailable))
    }

    @Test func instancesOnOneSuiteShareTheRest() {
        defer { tearDown() }
        ServiceRest(suiteName: suite).recordFailure(.notAuthorized, now: now)
        #expect(
            ServiceRest(suiteName: suite).status(now: now)
                == .resting(until: now.addingTimeInterval(15 * 60), reason: .notAuthorized))
        #expect(ServiceRest(suiteName: "\(suite)-other").status(now: now) == .ready)
        UserDefaults.standard.removePersistentDomain(forName: "\(suite)-other")
    }
}
