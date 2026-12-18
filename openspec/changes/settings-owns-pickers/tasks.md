# Tasks

Every test that proves a scenario links to it with `// Scenario: <capability>: <scenario name>` on the line above the test.

## 1. Settings

- [x] 1.1 Remove `TodayRadius`, `todayRadius`, `setTodayRadius` and `clearExpiredOverrides`, and add `Preferences.radius` and `setRadius`. Verify with RiderSettings tests linking `ride-locations: Changing the radius in Settings` and `ride-locations: Radius saved by an earlier version`, and app tests linking `verdict-display: Switching to a smaller radius` and `verdict-display: Midnight with the app open`.
- [x] 1.2 Add the Riding section (profile, location, radius) and the Notifications link to `SettingsView`. Verify with UI tests linking `verdict-display: Choosing the radius in Settings` and `ride-notifications: Notifications from Settings`.

## 2. Today and Radar

- [x] 2.1 Replace `PlaceChips` and `ChoicePicker` with a read-only `RidingLine` on Today and Radar, and update the UI tests that used the chips. Verify with UI tests linking `verdict-display: No pickers on Today` and `ride-radar: No pickers on Radar`.

## 3. Wrap-up

- [x] 3.1 Run `make lint`, `make test-kit`, `make build` and `openspec validate --all --strict`, then the Today, Radar, Alerts and Setup UI tests and the app's `ForecastControllerTests`. All must pass.
- [x] 3.2 Run `make spec-coverage CHANGE=settings-owns-pickers`, `CHANGE=rider-preferences` and `CHANGE=ride-radar`. They must pass.
