import Foundation
import Presentation
import Testing

@testable import RideOrNah

@MainActor
struct RideCalendarTests {
    /// A ride calendar on fixture weather from Monday 8 June, 06:00, with suggestions on and a stub
    /// calendar store in place of EventKit.
    static func ready(
        permission: CalendarPermission, answer: CalendarPermission = .allowed
    ) async -> (RideCalendar, StubCalendarStore, DateInterval) {
        let clock = MovableClock(NotificationCoordinatorTests.june(8, 6))
        let (forecast, model) = ForecastControllerTests.controller(clock: clock)
        await forecast.refresh(.foreground)
        model.update { $0.rideSuggestions = true }
        let store = StubCalendarStore(permission: permission, answer: answer)
        let defaults = UserDefaults(suiteName: "ride-calendar-\(UUID().uuidString)")!
        let calendar = RideCalendar(app: model, forecast: forecast, store: store, defaults: defaults)
        let range = calendar.suggestions(for: NotificationCoordinatorTests.june(9, 12)).first?.range
        return (calendar, store, range ?? DateInterval())
    }

    // Scenario: ride-calendar: Morning action
    @Test("Morning action")
    func morningAction() async {
        let clock = MovableClock(NotificationCoordinatorTests.june(8, 6))
        let (forecast, model) = ForecastControllerTests.controller(clock: clock)
        await forecast.refresh(.foreground)
        let calendar = RideCalendar(app: model, forecast: forecast, store: StubCalendarStore(permission: .allowed))
        let router = NotificationRouter(app: model)
        router.addToCalendar = { calendar.open($0) }
        model.selectedTab = .week
        let range = DateInterval(
            start: NotificationCoordinatorTests.june(8, 10), end: NotificationCoordinatorTests.june(8, 15))
        router.handle(action: CalendarAction.identifier, userInfo: CalendarAction.userInfo(range))
        #expect(model.selectedTab == .today)
        #expect(calendar.draft?.range == range)
        #expect(calendar.draft?.title == "Ride · My Bike")
    }

    @Test("Only rides saved in the editor are remembered")
    func onlySavedRidesAreRemembered() async {
        let (calendar, store, range) = await Self.ready(permission: .denied)
        calendar.open(range)
        calendar.finish(saved: false)
        #expect(calendar.added.isEmpty)
        calendar.open(range)
        calendar.finish(saved: true)
        #expect(calendar.added.map(\.range) == [range])
        #expect(calendar.suggestions(for: NotificationCoordinatorTests.june(9, 12)).first?.isAdded == true)
        #expect(calendar.app.store.addedRides.count == 1)
        #expect(store.saved.isEmpty)
    }

    // Scenario: ride-calendar: One-tap save
    @Test("One-tap save")
    func oneTapSave() async throws {
        let (calendar, store, range) = await Self.ready(permission: .allowed)
        await calendar.add(range)
        #expect(calendar.draft == nil)
        let saved = try #require(store.saved.first)
        #expect(saved.draft.title == "Ride · My Bike")
        #expect(saved.draft.range == range)
        #expect(saved.calendarID == nil)
        #expect(store.requests == 0)
        #expect(calendar.added.map(\.range) == [range])
        #expect(calendar.suggestions(for: NotificationCoordinatorTests.june(9, 12)).first?.isAdded == true)
    }

    // Scenario: ride-calendar: Asking on first save
    @Test("Asking on first save")
    func askingOnFirstSave() async {
        let (calendar, store, range) = await Self.ready(permission: .notAsked)
        await calendar.add(range)
        #expect(store.requests == 1)
        #expect(store.saved.count == 1)
        #expect(calendar.draft == nil)
        #expect(calendar.added.map(\.range) == [range])
        let later = calendar.suggestions(for: NotificationCoordinatorTests.june(10, 12)).first?.range
        await calendar.add(later ?? range)
        #expect(store.requests == 1)
    }

    // Scenario: ride-calendar: Never asked at launch
    @Test("Never asked at launch")
    func neverAskedAtLaunch() async {
        let (calendar, store, _) = await Self.ready(permission: .notAsked)
        calendar.refreshPermission()
        #expect(!calendar.suggestions(for: NotificationCoordinatorTests.june(9, 12)).isEmpty)
        #expect(store.requests == 0)
        #expect(calendar.permission == .notAsked)
    }

    // Scenario: ride-calendar: Access declined
    @Test("Access declined")
    func accessDeclined() async {
        let (calendar, store, range) = await Self.ready(permission: .notAsked, answer: .denied)
        await calendar.add(range)
        #expect(store.requests == 1)
        #expect(calendar.permission == .denied)
        #expect(calendar.draft?.range == range)
        #expect(calendar.draft?.title == "Ride · My Bike")
        #expect(store.saved.isEmpty)
        #expect(calendar.added.isEmpty)
        calendar.finish(saved: false)
        await calendar.add(range)
        #expect(store.requests == 1)
        #expect(calendar.draft?.range == range)
        #expect(AlertsView.calendarAccessOffNote.contains("Calendar access is off"))
        #expect(AlertsView.calendarAccessOffNote.contains("Settings"))
    }

    // Scenario: ride-calendar: Save fails
    @Test("Save fails")
    func saveFails() async {
        let (calendar, store, range) = await Self.ready(permission: .allowed)
        store.failsNextSave = true
        await calendar.add(range)
        #expect(store.saved.isEmpty)
        #expect(calendar.draft?.range == range)
        #expect(calendar.added.isEmpty)
        calendar.finish(saved: true)
        #expect(calendar.added.map(\.range) == [range])
    }

    // Scenario: ride-calendar: Picking asks first
    @Test("Picking asks first")
    func pickingAsksFirst() async {
        let (allowed, allowedStore, _) = await Self.ready(permission: .notAsked)
        await allowed.choose()
        #expect(allowedStore.requests == 1)
        #expect(allowed.showsChooser)

        let (declined, declinedStore, _) = await Self.ready(permission: .notAsked, answer: .denied)
        await declined.choose()
        #expect(declinedStore.requests == 1)
        #expect(!declined.showsChooser)
        #expect(declined.permission == .denied)
        await declined.choose()
        #expect(declinedStore.requests == 1)
    }

    // Scenario: ride-calendar: Picking a calendar
    @Test("Picking a calendar")
    func pickingACalendar() async throws {
        let (calendar, store, range) = await Self.ready(permission: .allowed)
        let rides = StubCalendarStore.calendars[1]
        calendar.setPick(rides)
        await calendar.add(range)
        #expect(try #require(store.saved.first).calendarID == rides.id)
        #expect(calendar.pick == rides)
    }

    // Scenario: ride-calendar: Picked calendar gone
    @Test("Picked calendar gone")
    func pickedCalendarGone() async throws {
        let (calendar, store, range) = await Self.ready(permission: .allowed)
        let rides = StubCalendarStore.calendars[1]
        calendar.setPick(rides)
        store.calendarIDs.remove(rides.id)
        await calendar.add(range)
        let saved = try #require(store.saved.first)
        #expect(saved.calendarID == nil)
        #expect(calendar.pick == nil)
        #expect(calendar.added.map(\.range) == [range])
    }

    @Test("Suggestions follow the setting")
    func suggestionsFollowTheSetting() async {
        let clock = MovableClock(NotificationCoordinatorTests.june(8, 6))
        let (forecast, model) = ForecastControllerTests.controller(clock: clock)
        await forecast.refresh(.foreground)
        let calendar = RideCalendar(app: model, forecast: forecast, store: StubCalendarStore(permission: .notAsked))
        #expect(calendar.suggestions(for: NotificationCoordinatorTests.june(9, 12)).isEmpty)
        model.update { $0.rideSuggestions = true }
        #expect(!calendar.suggestions(for: NotificationCoordinatorTests.june(9, 12)).isEmpty)
        forecast.setLocked(true)
        #expect(calendar.suggestions(for: NotificationCoordinatorTests.june(9, 12)).isEmpty)
    }
}
