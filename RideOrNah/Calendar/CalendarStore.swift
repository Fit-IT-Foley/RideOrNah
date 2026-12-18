import EventKit
import Foundation
import Presentation

/// Where the app stands with calendar access. Write-only is the most it ever asks for.
enum CalendarPermission: Equatable {
    case notAsked, allowed, denied
}

/// The calendar the rider picked in Alerts. Kept on this iPhone only: identifiers differ between devices.
struct CalendarPick: Codable, Equatable {
    var id: String
    var title: String
}

/// Adds ride events to the rider's calendar. It can only add: no reading, changing or deleting.
@MainActor
protocol CalendarStoring: AnyObject {
    var permission: CalendarPermission { get }
    /// Asks iOS for write-only access. iOS prompts only the first time; later calls return the answer.
    func requestWriteOnlyAccess() async -> CalendarPermission
    /// Whether the calendar the rider picked still exists. Looks it up by identifier only.
    func hasCalendar(id: String) -> Bool
    /// Saves `draft` as a new event in the calendar `calendarID` names, or the default calendar when
    /// it's nil.
    func save(_ draft: CalendarDraft, to calendarID: String?) throws
}

struct CalendarSaveError: Error {}

/// The live store. Holds the one `EKEventStore` the calendar chooser shares.
@MainActor
final class EventKitCalendarStore: CalendarStoring {
    let eventStore = EKEventStore()

    var permission: CalendarPermission {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: .notAsked
        case .writeOnly, .fullAccess: .allowed
        default: .denied
        }
    }

    func requestWriteOnlyAccess() async -> CalendarPermission {
        _ = try? await eventStore.requestWriteOnlyAccessToEvents()
        return permission
    }

    func hasCalendar(id: String) -> Bool { eventStore.calendar(withIdentifier: id) != nil }

    func save(_ draft: CalendarDraft, to calendarID: String?) throws {
        let event = EKEvent(eventStore: eventStore)
        event.title = draft.title
        event.startDate = draft.range.start
        event.endDate = draft.range.end
        event.location = draft.location
        event.notes = draft.notes
        guard
            let calendar = calendarID.flatMap(eventStore.calendar(withIdentifier:))
                ?? eventStore.defaultCalendarForNewEvents
        else { throw CalendarSaveError() }
        event.calendar = calendar
        try eventStore.save(event, span: .thisEvent, commit: true)
    }
}

#if DEBUG
    /// `-calendarAccess allowed|denied|notAsked` stands in for EventKit in UI tests, so they never
    /// depend on the system permission dialog. Its calendars stand in for the system chooser.
    @MainActor
    final class StubCalendarStore: CalendarStoring {
        static let calendars = [
            CalendarPick(id: "stub.personal", title: "Personal"), CalendarPick(id: "stub.rides", title: "Rides"),
        ]

        var permission: CalendarPermission
        /// What a request answers with. Allowed unless the stub started denied.
        let answer: CalendarPermission
        private(set) var requests = 0
        private(set) var saved: [(draft: CalendarDraft, calendarID: String?)] = []
        /// The calendars that exist. Tests remove one to stand for a deleted calendar.
        var calendarIDs = Set(calendars.map(\.id))
        /// Makes the next save throw, as EventKit does when a calendar can't take the event.
        var failsNextSave = false

        init(permission: CalendarPermission, answer: CalendarPermission = .allowed) {
            self.permission = permission
            self.answer = answer
        }

        func requestWriteOnlyAccess() async -> CalendarPermission {
            requests += 1
            if permission == .notAsked { permission = answer }
            return permission
        }

        func hasCalendar(id: String) -> Bool { calendarIDs.contains(id) }

        func save(_ draft: CalendarDraft, to calendarID: String?) throws {
            defer { failsNextSave = false }
            guard permission == .allowed, !failsNextSave else { throw CalendarSaveError() }
            saved.append((draft, calendarID))
        }
    }
#endif
