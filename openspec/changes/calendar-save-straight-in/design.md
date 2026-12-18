# Design

## Context

`RideCalendar.add(_:)` builds a `CalendarDraft` and `RootView` shows it in `CalendarEditor`, a wrapper around `EKEventEditViewController`. On iOS 17 and later that editor runs out of process, so the app needed no calendar permission and learned only "saved" or "cancelled". The owner decided on 15 Dec 2026 to save suggestions straight in, in one tap, to a calendar the rider picks.

## Decisions

### Permission: write-only access, with the system calendar chooser

EventKit offers two levels for events:

| | Write-only (`requestWriteOnlyAccessToEvents`) | Full (`requestFullAccessToEvents`) |
|---|---|---|
| Save new events | Yes | Yes |
| Read, change or delete events | No | Yes |
| List calendars in the app | No. `calendars(for:)` returns one virtual calendar | Yes |
| `EKCalendarChooser` | Yes. It runs out of process and shows only writable calendars | Yes |
| System prompt | "…would like to add events to your calendar" | "…would like full access to your calendar" |

We use **write-only access** and pick the calendar with the **system's own `EKCalendarChooser`**. Apple documents this exact pairing ("Accessing Calendar using EventKit and EventKitUI", the RepeatingLessons sample): with write-only access the chooser lists the rider's writable calendars, and the app saves to the one picked, or to the default calendar when none is picked.

Trade-off:
- **What we give up:** the app can't draw its own calendar list or show calendar colours, and it can't tell whether a ride it saved was later moved or deleted. The picker is Apple's screen, styled by iOS. `AddedRide` still tracks what the rider added through the app, as before.
- **What we keep:** the rider never sees a "full access" prompt, and the app stays unable to read the calendar, which matches "we never read your calendar".
- **Rejected:** full access used only to list calendars. It would let the app read every event, its prompt says so, and the rider can't tell we only list calendars. Not worth a custom list.
- **Rejected:** keeping the editor and only skipping it after the first save. It doesn't give one-tap saves into a chosen calendar.

The picked calendar's name: the chooser hands back an `EKCalendar`. Alerts shows its `title` when iOS provides one, otherwise "Picked calendar". Whether a write-only app gets the real title is checked on a device (see manual checks).

### When the app asks

Only from `RideCalendar.add(_:)` and `RideCalendar.choose()`, when `permission == .notAsked`. Never from `init`, the app's launch or Alerts' `onAppear`. iOS shows its own prompt once; afterwards `requestAccess` returns the stored answer without a prompt, so the app treats `.denied` and `.restricted` alike and doesn't ask again.

### The flow

`RideCalendar.add(_ range:) async`:
1. Build the `CalendarDraft` as now.
2. `.notAsked`: ask for write-only access, then continue with the answer.
3. `.allowed`: `store.save(draft, to: pickedID)`. Success records the `AddedRide`. A thrown error falls back to the editor.
4. `.denied` or `.restricted`: show the editor (`draft = …`). `RideCalendar.accessOff` becomes true so Alerts can explain.

`RideCalendar.open(_:)` keeps the editor path for the notification action. A ride added from the Lock Screen should be one the rider looked at, and the editor shows it.

Before saving, `RideCalendar` checks the pick with `store.hasCalendar(id:)`. When it's gone, it clears the pick (Alerts shows "Default calendar" again) and saves to the default calendar. `EventKitCalendarStore.save` uses `calendar(withIdentifier:)`, or `defaultCalendarForNewEvents` for nil.

### EventKit behind a protocol

```swift
@MainActor protocol CalendarStoring: AnyObject {
    var permission: CalendarPermission { get }          // notAsked, allowed, denied
    func requestWriteOnlyAccess() async -> CalendarPermission
    func hasCalendar(id: String) -> Bool                 // looks a picked identifier up, nothing else
    func save(_ draft: CalendarDraft, to calendarID: String?) throws  // nil: the default calendar
}
```

`EventKitCalendarStore` is the live one and owns the single `EKEventStore`, which the chooser also needs. In DEBUG builds, `StubCalendarStore` records requests and saves, can lose a calendar and can fail a save; `RideOrNahTests` use it directly, and `-calendarAccess allowed|denied|notAsked` swaps it in for UI tests, with two calendars, "Personal" and "Rides", and a SwiftUI list standing in for `EKCalendarChooser`, so no UI test depends on the real permission dialog. `-calendarStub save|cancel` still answers the editor.

### Where the choice lives

`CalendarPick` (`id`, `title`) is stored in `UserDefaults.standard` under `calendarPick`, not in `RiderPreferences`, so it stays on this iPhone. Calendar identifiers differ between devices, and iCloud sync would carry a meaningless ID.

### Privacy

No data leaves the device because of this change. iOS writes the event and syncs the calendar however the rider has set it up, as for any event they add. The App Store privacy label and the privacy manifest are unchanged. `openspec/config.yaml` records the rule as a hard constraint.

## Risks

- iOS could change what a write-only app gets back from the chooser. If `calendar(withIdentifier:)` returns nil for a picked calendar, rides go to the default calendar. A manual check on a device confirms the pick is honoured.
- A rider who declined once has to go to Settings to turn access on. Alerts says so, and the editor keeps working in the meantime.
