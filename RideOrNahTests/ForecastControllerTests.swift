import Foundation
import RiderSettings
import Testing
import VerdictEngine
import WeatherData

@testable import RideOrNah

/// A clock tests can move.
final class MovableClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date
    init(_ date: Date) { current = date }
    var now: Date { lock.withLock { current } }
    func set(_ date: Date) { lock.withLock { current = date } }
    var function: @Sendable () -> Date { { self.now } }
}

@MainActor
struct ForecastControllerTests {
    static func monday(_ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 8, hour: hour, minute: minute))!
    }

    static func controller(
        clock: MovableClock, scenario: FixtureProvider.Scenario = .clearDay
    ) -> (ForecastController, AppModel) {
        let model = AppModel.preview()
        let cache = ForecastCache(
            directory: FileManager.default.temporaryDirectory.appending(path: "ControllerTests-\(UUID().uuidString)"))
        let controller = ForecastController(
            app: model, source: .fixture(scenario), clock: clock.function, cache: cache, budget: nil)
        return (controller, model)
    }

    @Test func aLiveRefreshWaitsOutWeatherKitsRest() async {
        let clock = MovableClock(Self.monday(9))
        let model = AppModel.preview()
        let suite = "controller-rest-\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let rest = ServiceRest(suiteName: suite)
        rest.recordFailure(.serviceUnavailable, now: Self.monday(8, 55))
        let directory = FileManager.default.temporaryDirectory.appending(path: "ControllerRest-\(UUID().uuidString)")
        let controller = ForecastController(
            app: model, source: .live, clock: clock.function, cache: ForecastCache(directory: directory), budget: nil,
            rest: rest)
        await controller.refresh(.foreground)
        #expect(controller.snapshot?.networkRequests == 0)
        #expect(controller.snapshot?.outcome == .serviceUnavailable)
        #expect(controller.attribution == .fixture)
    }

    // Scenario: verdict-display: Pull too soon
    @Test("Pull too soon")
    func pullTooSoon() async {
        let clock = MovableClock(Self.monday(6))
        let (controller, _) = Self.controller(clock: clock)
        await controller.refresh(.foreground)
        #expect(controller.message == nil)
        clock.set(Self.monday(6, 5))
        await controller.refresh(.manual)
        #expect(controller.message == "Already up to date")
        #expect(controller.snapshot?.outcome == .alreadyCurrent)
    }

    // Scenario: verdict-display: Switching to a smaller radius
    @Test("Switching to a smaller radius")
    func switchingToASmallerRadius() async {
        let clock = MovableClock(Self.monday(6))
        let (controller, model) = Self.controller(clock: clock)
        await controller.refresh(.foreground)
        #expect(controller.today?.word == "RIDE")
        model.update { $0.setTodayRadius(.local, now: clock.now, calendar: .current) }
        await controller.refresh(.foreground)
        #expect(controller.snapshot?.samples.count == 1)
        #expect(controller.today?.word == "RIDE")
        #expect(controller.today?.directions == nil)
    }

    // Scenario: verdict-display: Midnight with the app open
    @Test("Midnight with the app open")
    func midnightWithTheAppOpen() async {
        let clock = MovableClock(Self.monday(23, 59))
        let (controller, model) = Self.controller(clock: clock)
        model.update { $0.setTodayRadius(.km160, now: clock.now, calendar: .current) }
        await controller.refresh(.foreground)
        clock.set(Self.monday(23, 59).addingTimeInterval(120))
        controller.handleDayChange()
        #expect(model.preferences?.todayRadius == nil)
        #expect(model.preferences?.radius(on: clock.now, calendar: .current) == .km40)
        #expect(Calendar.current.isDate(controller.outlook?.first?.day ?? .distantPast, inSameDayAs: clock.now))
    }

    // Scenario: ride-radar: Radar right after Today
    @Test("Radar right after Today")
    func radarRightAfterToday() async {
        let clock = MovableClock(Self.monday(8, 20))
        let (controller, _) = Self.controller(clock: clock)
        await controller.refresh(.foreground)
        let fetched = controller.snapshot?.fetchedAt
        #expect(fetched != nil)
        // Opening Radar a minute later refreshes under the foreground rule: nothing is refetched.
        clock.set(Self.monday(8, 21))
        await controller.refresh(.foreground)
        #expect(controller.snapshot?.fetchedAt == fetched)
        #expect(controller.radar?.hours.first?.areas.count == 9)
        #expect(controller.radarAreas.count == 9)
    }

    @Test func everyHourIsReadyBeforeTheSliderMoves() async {
        let clock = MovableClock(Self.monday(8, 20))
        let (controller, _) = Self.controller(clock: clock, scenario: .westEveningFront)
        await controller.refresh(.foreground)
        let snapshot = controller.snapshot
        let hours = controller.radar?.hours ?? []
        #expect(hours.count == 16)
        #expect(hours.allSatisfy { $0.areas.count == 9 })
        let five = hours.first { Calendar.current.component(.hour, from: $0.start) == 17 }
        #expect(five?.areas.first { $0.position == .ring(.w, .outer) }?.verdict == .nah)
        #expect(controller.snapshot == snapshot)
    }

    @Test func radarStartsAtTheNewHour() async {
        let clock = MovableClock(Self.monday(8, 20))
        let (controller, _) = Self.controller(clock: clock)
        await controller.refresh(.foreground)
        #expect(controller.radar?.hours.first?.start == Self.monday(8))
        clock.set(Self.monday(9, 5))
        controller.evaluate()
        #expect(controller.radar?.hours.first?.start == Self.monday(9))
    }

    // Scenario: ride-radar: Profile switched on Today
    @Test("Profile switched on Today")
    func profileSwitchedOnToday() async {
        let clock = MovableClock(Self.monday(8, 20))
        let (controller, model) = Self.controller(clock: clock, scenario: .gusty)
        await controller.refresh(.foreground)
        #expect(controller.radar?.hours.first?.areas.allSatisfy { $0.verdict == .nah } == true)
        // Today's profile chip switches to a profile that ignores wind; RootView re-evaluates.
        model.update { preferences in
            var calm = preferences.addProfile(named: "Calm")
            calm.limits.wind = .off
            calm.limits.gusts = .off
            preferences.update(calm)
            try? preferences.activate(calm.id)
        }
        controller.evaluate()
        #expect(controller.radar?.hours.first?.areas.allSatisfy { $0.verdict == .ride } == true)
    }

    // MARK: On-screen cadence

    /// Runs `keepFresh` with a sleep that moves the clock instead of waiting, and stops it (as
    /// leaving the foreground would) once the clock would pass `until`. Returns every refresh start.
    static func onScreen(
        _ controller: ForecastController, clock: MovableClock, until end: Date
    ) async -> [Date] {
        var starts: [Date] = []
        var seen = controller.lastAttempt
        await controller.keepFresh { seconds in
            if let attempt = controller.lastAttempt, attempt != seen {
                starts.append(attempt)
                seen = attempt
            }
            let next = clock.now.addingTimeInterval(seconds)
            guard next <= end else { throw CancellationError() }
            clock.set(next)
        }
        return starts
    }

    // Scenario: weather-data: Open for an hour
    @Test("Open for an hour")
    func openForAnHour() async {
        let clock = MovableClock(Self.monday(8))
        let (controller, _) = Self.controller(clock: clock)
        await controller.refresh(.foreground)
        #expect(controller.snapshot?.fetchedAt == Self.monday(8))
        let starts = await Self.onScreen(controller, clock: clock, until: Self.monday(9, 5))
        #expect(starts == [Self.monday(8, 30), Self.monday(9)])
        #expect(controller.snapshot?.fetchedAt == Self.monday(9))
        #expect(controller.snapshot?.samples.count == 9)
    }

    // Scenario: weather-data: Back on screen soon after a fetch
    @Test("Back on screen soon after a fetch")
    func backOnScreenSoonAfterAFetch() async {
        let clock = MovableClock(Self.monday(8))
        let (controller, _) = Self.controller(clock: clock)
        await controller.refresh(.foreground)
        clock.set(Self.monday(8, 20))
        let starts = await Self.onScreen(controller, clock: clock, until: Self.monday(8, 35))
        #expect(starts == [Self.monday(8, 30)])
        #expect(controller.snapshot?.fetchedAt == Self.monday(8, 30))
    }

    // Scenario: weather-data: Back on screen after the forecast went stale
    @Test("Back on screen after the forecast went stale")
    func backOnScreenAfterTheForecastWentStale() async {
        let clock = MovableClock(Self.monday(8))
        let (controller, _) = Self.controller(clock: clock)
        await controller.refresh(.foreground)
        clock.set(Self.monday(8, 40))
        let starts = await Self.onScreen(controller, clock: clock, until: Self.monday(8, 45))
        #expect(starts == [Self.monday(8, 40)])
        #expect(controller.snapshot?.fetchedAt == Self.monday(8, 40))
    }

    // Scenario: weather-data: On screen while WeatherKit rests
    @Test("On screen while WeatherKit rests")
    func onScreenWhileWeatherKitRests() async {
        let clock = MovableClock(Self.monday(9))
        let model = AppModel.preview()
        let suite = "controller-cadence-rest-\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let rest = ServiceRest(suiteName: suite)
        // WeatherKit gave a retry time past the end of the test, so nothing here reaches it.
        rest.recordFailure(.serviceUnavailable, now: Self.monday(8, 55), retryAfter: Self.monday(11))
        let directory = FileManager.default.temporaryDirectory.appending(path: "CadenceRest-\(UUID().uuidString)")
        let controller = ForecastController(
            app: model, source: .live, clock: clock.function, cache: ForecastCache(directory: directory), budget: nil,
            rest: rest)
        await controller.refresh(.foreground)
        let starts = await Self.onScreen(controller, clock: clock, until: Self.monday(10, 5))
        #expect(starts == [Self.monday(9, 30), Self.monday(10)])
        #expect(controller.snapshot?.networkRequests == 0)
        #expect(controller.snapshot?.outcome == .serviceUnavailable)
    }

    // Scenario: weather-data: Away or without access
    @Test("Away or without access")
    func awayOrWithoutAccess() async {
        let clock = MovableClock(Self.monday(8))
        let (controller, _) = Self.controller(clock: clock)
        await controller.refresh(.foreground)
        // Leaving the foreground cancels the on-screen task: no refresh, however long it's away.
        let task = Task { await controller.keepFresh() }
        task.cancel()
        await task.value
        clock.set(Self.monday(10))
        #expect(controller.lastAttempt == Self.monday(8))
        #expect(controller.snapshot?.fetchedAt == Self.monday(8))
        // Without a subscription, the timer comes round but fetches nothing.
        controller.setLocked(true)
        let starts = await Self.onScreen(controller, clock: clock, until: Self.monday(11, 5))
        #expect(starts == [Self.monday(10), Self.monday(10, 30), Self.monday(11)])
        #expect(controller.snapshot == nil)
    }
}
