# Tasks

Every test that proves a scenario links to it with `// Scenario: ride-calendar: <scenario name>` on the line above the test.

## 1. Calendar store

- [x] 1.1 Add `CalendarStoring`, `CalendarPermission` and `EventKitCalendarStore` (write-only access, save to the picked or default calendar), and in DEBUG `StubCalendarStore`, chosen by `-calendarAccess`. Verify with `make build`.
- [x] 1.2 Add `NSCalendarsWriteOnlyAccessUsageDescription` to `project.yml`, with no full-access key. Verify with an `AppBundleTests` test linking `ride-calendar: Write-only permission declared`.

## 2. Saving straight in

- [x] 2.1 Make `RideCalendar.add(_:)` async: ask once when never asked, save straight in when allowed, fall back to the editor when access is off or the save fails. Keep `open(_:)` for the notification action. Verify with `RideCalendarTests` linking `ride-calendar: One-tap save`, `ride-calendar: Asking on first save`, `ride-calendar: Never asked at launch`, `ride-calendar: Access declined` and `ride-calendar: Save fails`.
- [x] 2.2 Add the picked calendar (`CalendarPick`, kept in local defaults) and `RideCalendar.choose()`. Verify with `RideCalendarTests` linking `ride-calendar: Picking a calendar`, `ride-calendar: Picking asks first` and `ride-calendar: Picked calendar gone`.

## 3. Screens

- [x] 3.1 Add "Save rides to" and the access-off note to Alerts' Ride suggestions card, with `CalendarPicker` wrapping `EKCalendarChooser`. Verify with `CalendarTests` UI tests linking `ride-calendar: One-tap save`, `ride-calendar: Picking a calendar`, `ride-calendar: Access declined`, `ride-calendar: Saving a ride` and `ride-calendar: Cancelling`.
- [x] 3.2 Update `docs/privacy-policy.md`, `openspec/config.yaml` and `docs/manual-checks.md` (a device check that a picked calendar is honoured).

## 4. Wrap-up

- [x] 4.1 Run `make lint`, `make test-kit`, `make build` and `openspec validate --all --strict`, then `CalendarTests`, `RideCalendarTests` and `AppBundleTests` on the simulator. All must pass.
- [x] 4.2 Run `make spec-coverage CHANGE=calendar-save-straight-in`. It must pass.
