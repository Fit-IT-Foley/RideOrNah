import Foundation
import Observation
import Presentation
import RiderSettings
import VerdictEngine

/// Ride suggestions: which stretches to offer, saving them straight into the rider's calendar (or
/// the event editor when that isn't allowed), and the rides the rider has added, re-checked against
/// each newer forecast. Only ever adds events: never reads, changes or deletes them.
@Observable
final class RideCalendar {
    let app: AppModel
    let forecast: ForecastController
    let store: any CalendarStoring
    private let defaults: UserDefaults
    /// The event editor on screen, if any.
    var draft: CalendarDraft?
    /// The system calendar chooser on screen.
    var showsChooser = false
    private(set) var added: [AddedRide]
    /// Calendar access as last seen. Read from iOS, never asked for here.
    private(set) var permission: CalendarPermission
    /// The calendar rides are saved to, or nil for the rider's default calendar.
    private(set) var pick: CalendarPick?
    #if DEBUG
        /// `-calendarStub save|cancel` answers for the editor in UI tests.
        let stub: String?
    #endif

    static let pickKey = "calendarPick"

    init(app: AppModel, forecast: ForecastController, store: any CalendarStoring, defaults: UserDefaults = .standard) {
        self.app = app
        self.forecast = forecast
        self.store = store
        self.defaults = defaults
        app.store.pruneAddedRides(now: forecast.clock(), calendar: forecast.calendar)
        added = app.store.addedRides
        permission = store.permission
        pick = defaults.data(forKey: Self.pickKey).flatMap { try? JSONDecoder().decode(CalendarPick.self, from: $0) }
        #if DEBUG
            stub = UserDefaults.standard.string(forKey: "calendarStub")
        #endif
    }

    /// The app's calendar store: EventKit, or in debug builds a stand-in chosen by `-calendarAccess`.
    static func live(app: AppModel, forecast: ForecastController) -> RideCalendar {
        var store: any CalendarStoring = EventKitCalendarStore()
        #if DEBUG
            switch UserDefaults.standard.string(forKey: "calendarAccess") {
            case "allowed": store = StubCalendarStore(permission: .allowed)
            case "denied": store = StubCalendarStore(permission: .denied)
            case "notAsked": store = StubCalendarStore(permission: .notAsked)
            default: break
            }
            if UserDefaults.standard.bool(forKey: "resetPreferences") {
                UserDefaults.standard.removeObject(forKey: pickKey)
            }
        #endif
        return RideCalendar(app: app, forecast: forecast, store: store)
    }

    var isOn: Bool { app.preferences?.rideSuggestions ?? false }

    /// The day's suggestions, or none while they're off, locked, stale or Unknown.
    func suggestions(for day: Date) -> [RideSuggestion] {
        guard !forecast.isLocked,
            let evaluation = forecast.outlook?.first(where: { forecast.calendar.isDate($0.day, inSameDayAs: day) })
        else { return [] }
        return SuggestionPresenter(formatter: forecast.formatter).suggestions(
            for: evaluation, isOn: isOn, added: added, fetchedAt: forecast.snapshot?.fetchedAt, now: forecast.clock())
    }

    /// Add to Calendar: saves the ride straight in when calendar access allows it, asking once
    /// if it was never asked, and otherwise opens the event editor.
    func add(_ range: DateInterval) async {
        guard let draft = makeDraft(range) else { return }
        if permission == .notAsked { permission = await store.requestWriteOnlyAccess() }
        guard permission == .allowed else { return show(draft) }
        do {
            try store.save(draft, to: savingCalendarID())
            record(draft)
        } catch {
            show(draft)
        }
    }

    /// Opens the event editor for `range`, as the notification's Add to Calendar action does.
    func open(_ range: DateInterval) {
        guard let draft = makeDraft(range) else { return }
        show(draft)
    }

    /// Called when the editor closes. Only a saved event is remembered.
    func finish(saved: Bool) {
        defer { draft = nil }
        guard saved, let draft else { return }
        record(draft)
    }

    /// "Save rides to" in Alerts: asks for write-only access once if it was never asked, then opens
    /// the system calendar chooser. While access is off, Alerts explains instead.
    func choose() async {
        if permission == .notAsked { permission = await store.requestWriteOnlyAccess() }
        showsChooser = permission == .allowed
    }

    /// The rider's pick from the chooser, or nil for the default calendar. Kept on this iPhone only.
    func setPick(_ pick: CalendarPick?) {
        self.pick = pick
        if let pick, let data = try? JSONEncoder().encode(pick) {
            defaults.set(data, forKey: Self.pickKey)
        } else {
            defaults.removeObject(forKey: Self.pickKey)
        }
    }

    /// Re-reads access from iOS, for when the rider changed it in Settings. Never asks.
    func refreshPermission() { permission = store.permission }

    /// The picked calendar, or nil for the default one when nothing is picked or the pick is gone.
    private func savingCalendarID() -> String? {
        guard let pick else { return nil }
        guard store.hasCalendar(id: pick.id) else {
            setPick(nil)
            return nil
        }
        return pick.id
    }

    private func makeDraft(_ range: DateInterval) -> CalendarDraft? {
        guard let preferences = app.preferences else { return nil }
        return CalendarDraft(
            range: range, profileName: preferences.activeProfile.name, placeName: forecast.place?.name ?? "",
            radius: preferences.radius(on: range.start, calendar: forecast.calendar),
            fetchedAt: forecast.snapshot?.fetchedAt ?? forecast.clock(), formatter: forecast.formatter)
    }

    private func show(_ draft: CalendarDraft) {
        self.draft = draft
        #if DEBUG
            if let stub { finish(saved: stub == "save") }
        #endif
    }

    private func record(_ draft: CalendarDraft) {
        app.store.recordAddedRide(
            AddedRide(
                range: draft.range, profileName: app.preferences?.activeProfile.name ?? "",
                placeName: draft.location))
        added = app.store.addedRides
    }

    /// Added rides still ahead, re-checked with the newest forecast.
    var statuses: [AddedRideStatus] {
        guard !forecast.isLocked, let preferences = app.preferences, let snapshot = forecast.snapshot else { return [] }
        let now = forecast.clock()
        guard
            let input = snapshot.evaluationInput(
                profile: preferences.activeProfile.snapshot, now: now, calendar: forecast.calendar)
        else { return [] }
        let check = AddedRideCheck(formatter: forecast.formatter)
        return added.filter { $0.end > now }.map {
            check.status($0, evaluation: VerdictEngine.evaluate(range: $0.range, in: input))
        }
    }
}
