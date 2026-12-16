# Tasks

Every test that proves a scenario links to it with `// Scenario: <capability>: <scenario name>` on the line above the test.

## 1. Weather data

- [x] 1.1 Set `RefreshPurpose.foreground.reuseInterval` to 30 minutes. Verify with WeatherData tests linking `weather-data: Reopening the app` and `weather-data: Reopening after 40 minutes`.
- [x] 1.2 Add `ForegroundCadence.nextRefresh(fetchedAt:lastAttempt:now:)` with `CadenceTests`, and a store test linking `weather-data: On screen with the budget spent`.

## 2. On-screen refresh

- [x] 2.1 Record `lastAttempt` in `ForecastController.refresh(_:)`, add `keepFresh(sleep:)`, and run it from `RootView` in a task tied to the active scene phase, alongside the access check and forecast refresh on return, which stay in that order. Verify with `ForecastControllerTests` linking `weather-data: Open for an hour`, `weather-data: Back on screen soon after a fetch`, `weather-data: Back on screen after the forecast went stale`, `weather-data: On screen while WeatherKit rests` and `weather-data: Away or without access`.

## 3. Notifications

- [x] 3.1 Set `BackgroundRefresh.lead` to 15 minutes, add `BackgroundRefresh.nextBegin(fireDates:now:)`, and have `NotificationCoordinator.rebuild` ask for it and record `backgroundRefreshBegins`. Verify with `NotificationCoordinatorTests` linking `ride-notifications: Refresh runs in time` and `ride-notifications: Once per notification`.

## 4. Wrap-up

- [x] 4.1 Run `make lint`, `make test-kit`, `make build` and `openspec validate --all --strict`, then `ForecastControllerTests` and `NotificationCoordinatorTests` on the simulator. All must pass.
- [x] 4.2 Run `make spec-coverage CHANGE=refresh-cadence`. It must pass.
