# Proposal

## Why

TestFlight feedback: adding a ride suggestion goes through the system event editor every time, so "Add to Calendar" is really three taps and a review of a form the app already filled in. The owner decided on 15 Dec 2026 ("Save straight in"): save suggestions straight into a calendar the rider picks, in one tap. Ask for calendar permission once, only when the rider first saves or picks a calendar, never at launch.

This reverses the `ride-calendar` rule that the app "SHALL NOT request calendar permission". The app still only adds new events. It never reads, changes or deletes them.

## What Changes

- "Add to Calendar" saves the ride straight into the rider's calendar, with the same title, times, place and notes the editor was pre-filled with, and marks it Added. No editor appears.
- The first time the rider adds a suggestion or picks a calendar, the app asks for **write-only** calendar access (`requestWriteOnlyAccessToEvents`). It never asks at launch, and never asks for full access.
- Alerts, under "Ride suggestions", shows "Save rides to" with the picked calendar, or "Default calendar" until one is picked. Tapping it opens the system calendar chooser, which shows the rider's writable calendars. The choice is kept on this iPhone only.
- If access is declined or restricted, "Add to Calendar" opens the system event editor as before, and Alerts says access is off and where to turn it on. If a direct save fails, such as when the picked calendar was deleted, the editor opens instead.
- If the picked calendar no longer exists, rides go to the default calendar.
- Not changed: the daily notification's "Add to Calendar" action still opens the editor pre-filled, so a ride added from the Lock Screen is one the rider has looked at. Remembering added rides and warnings for added rides are unchanged.

## Capabilities

### New Capabilities
- None.

### Modified Capabilities
- `ride-calendar`: suggestions save straight into the rider's chosen calendar with write-only access. The system editor becomes the fallback when access is off or a save fails.

## Impact

- Code: `RideCalendar` gains a `CalendarStoring` dependency (EventKit behind a protocol), the picked calendar, and an async `add(_:)` that saves or falls back to the editor. `open(_:)` keeps the editor path for the notification action. New `EventKitCalendarStore`, `CalendarPicker` (wrapping `EKCalendarChooser`) and, in DEBUG, `StubCalendarStore` chosen by `-calendarAccess`. `AlertsView` shows "Save rides to" and the access-off note. `project.yml` adds `NSCalendarsWriteOnlyAccessUsageDescription`.
- WeatherKit requests: none added.
- `openspec/config.yaml`: EventKit joins the tech stack, and a hard constraint records the write-only calendar rule (owner decision, 15 Dec 2026).

## Privacy impact

- New permission: write-only calendar access, asked once on first save or calendar pick, never at launch. The system prompt shows our purpose string, which says the app only adds rides and can't see the calendar.
- With write-only access iOS gives the app no way to read events or list calendars. The calendar chooser runs in a system process, and the app only learns which calendar was picked.
- Data that leaves the device: none. Events are written to the rider's calendar by iOS, which syncs it however the rider has set it up, as with any event they add. The picked calendar's identifier and name stay in this iPhone's local settings and aren't synced or sent anywhere.
- The App Store privacy label doesn't change (Coarse Location only, for the radar, not linked, not tracking). Calendar data isn't collected. The privacy manifest needs no change. `docs/privacy-policy.md` is updated to describe the access.
