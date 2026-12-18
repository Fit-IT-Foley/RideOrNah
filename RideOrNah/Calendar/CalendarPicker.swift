import EventKit
import EventKitUI
import SwiftUI

/// The system calendar chooser. With write-only access it runs outside the app and lists only
/// the rider's writable calendars; the app learns only which one was picked.
struct CalendarPicker: View {
    @Environment(RideCalendar.self) private var calendar

    var body: some View {
        #if DEBUG
            if calendar.store is StubCalendarStore {
                StubCalendarList { finish($0) }
            } else {
                chooser
            }
        #else
            chooser
        #endif
    }

    @ViewBuilder var chooser: some View {
        if let store = calendar.store as? EventKitCalendarStore {
            SystemCalendarChooser(eventStore: store.eventStore, selectedID: calendar.pick?.id) { finish($0) }
                .ignoresSafeArea()
        }
    }

    func finish(_ pick: CalendarPick?) {
        if let pick { calendar.setPick(pick) }
        calendar.showsChooser = false
    }
}

/// `EKCalendarChooser` for one writable calendar, with Done and Cancel.
private struct SystemCalendarChooser: UIViewControllerRepresentable {
    let eventStore: EKEventStore
    let selectedID: String?
    /// The picked calendar on Done, nil on Cancel.
    let done: (CalendarPick?) -> Void

    func makeUIViewController(context: Context) -> UINavigationController {
        let chooser = EKCalendarChooser(
            selectionStyle: .single, displayStyle: .writableCalendarsOnly, entityType: .event, eventStore: eventStore)
        chooser.showsDoneButton = true
        chooser.showsCancelButton = true
        chooser.delegate = context.coordinator
        if let calendar = selectedID.flatMap(eventStore.calendar(withIdentifier:)) {
            chooser.selectedCalendars = [calendar]
        }
        return UINavigationController(rootViewController: chooser)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    final class Coordinator: NSObject, EKCalendarChooserDelegate {
        let done: (CalendarPick?) -> Void
        init(done: @escaping (CalendarPick?) -> Void) { self.done = done }

        func calendarChooserDidFinish(_ chooser: EKCalendarChooser) {
            done(chooser.selectedCalendars.first.map { CalendarPick(id: $0.calendarIdentifier, title: $0.title) })
        }

        func calendarChooserDidCancel(_ chooser: EKCalendarChooser) { done(nil) }
    }
}

#if DEBUG
    /// Stands in for the system chooser while `-calendarAccess` stubs EventKit in UI tests.
    private struct StubCalendarList: View {
        let done: (CalendarPick?) -> Void

        var body: some View {
            NavigationStack {
                List(StubCalendarStore.calendars, id: \.id) { pick in
                    Button(pick.title) { done(pick) }
                }
                .navigationTitle("Choose Calendar")
                .toolbar { Button("Cancel") { done(nil) } }
            }
        }
    }
#endif
