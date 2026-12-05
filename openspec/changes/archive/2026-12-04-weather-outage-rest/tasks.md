# Tasks

Every test that proves a scenario links to it with `// Scenario: weather-data: <scenario name>` on the line above the test. The scenario names each task lists are the ones its tests must link.

## 1. Rest state

- [x] 1.1 Add `ServiceRest` to `WeatherData`, with `status(now:)`, `recordFailure(_:now:retryAfter:)` and `recordSuccess()`, stored in the suite's defaults under `weather.rest.until`, `weather.rest.reason` and `weather.rest.streak`. The first rest is 15 minutes, doubling up to 2 hours, a later retry time wins, and a rest ending more than 24 hours ahead counts as expired. Verify with WeatherData tests using a fake clock: the durations are 15, 30 and 60 minutes, then 2 hours twice; a retry time 3 hours out is honored; `recordSuccess` returns the status to `.ready`; and two instances on the same suite see each other's rest.

## 2. Forecast store

- [x] 2.1 Change `ForecastStore` to reserve 1 from the budget as each request starts, instead of all stale points up front. Stop starting requests when a reservation returns 0. Verify the existing tests linked to "Budget exhausted" and "New day" still pass, and add a test where 4 requests are left and a 9-point refresh sends exactly 4.
- [x] 2.2 Stop starting requests at the first failure before any success in a refresh, and report the points never requested as failed. Verify with a scripted provider and tests linked to "Refresh stops at the first refusal", "One failed point after others arrive" and "Offline doesn't start a rest". The first test must check that at most 4 requests are sent and that today's budget drops by the number sent. Check that the test linked to "Some ring points fail" still passes.
- [x] 2.3 Add an optional `rest: ServiceRest?` to `ForecastStore`, ignored when the provider makes no network requests. Start a rest when a refresh delivers nothing because of `serviceUnavailable` or `notAuthorized`, and end it on any delivered point. While resting, send nothing unless the purpose is `.manual`. After a rest, or on a manual refresh during one, send the first stale point alone before the others. Verify with a fake clock and tests linked to "Rest grows while failures continue", "Try again during a rest" and "A day of refusals". The last one refreshes every 5 minutes for 24 hours against a provider that always refuses, and asserts 20 requests or fewer, with every refresh that sent nothing reporting `notAuthorized`.

## 3. App and widgets

- [x] 3.1 Add a `rest` property to `WidgetLoader` and fill it in `RideOrNahWidgets.loader()` from the app group. Verify with a Presentation test linked to "Widget during a rest": a widget loader whose shared rest began 10 minutes earlier makes no request, uses the 3-hour-old cached forecast with its age, and reports `serviceUnavailable`.
- [x] 3.2 Pass one `ServiceRest(suiteName: group)` from `ForecastController.live` to every live store it builds, `backgroundEvaluation` included, and from the DEBUG pipeline screen's live source. Verify with an app unit test that a resting rest in the app group stops a live-configured `ForecastController` refresh from calling its provider. Also run `make test` on the `RideOrNah iOS 26` simulator and check that it passes.

## 4. Setup documentation and weather-provider's live checks

- [x] 4.1 Add the App Services step to "One-time setup" in `docs/app-store-connect.md`: tick WeatherKit on the App Services tab for `com.rideornah.RideOrNah` and `com.rideornah.RideOrNah.Widgets`. Say that neither Xcode nor `asc` sets it. Give the symptom: "Apple Weather isn't responding" everywhere, with a 401 from `weatherkit.apple.com/v3/token` and `WDSJWTAuthenticatorServiceListener.Errors` code 2 in the device log. Give the simulator check, with launch arguments `-openWeatherDebug YES -weatherSource live -skipFirstRun YES -accessStub active`, expecting "Outcome: complete". Verify that the section names both IDs, the symptom and the check.
- [x] 4.2 (needs Developer Program) Run `weather-provider` tasks 3.2, 3.3 and 5.1 on the `RideOrNah iOS 26` simulator with a signed DEBUG build. A 25 mi fetch should return 9 samples whose hourly data starts 12 hours before today, there should be no authorization errors in the log, and the live Apple Weather mark and legal link should show. Tick those tasks in `openspec/changes/weather-provider/tasks.md` with the date. Verify that `openspec list` shows `weather-provider` with every task done.

## 5. Wrap-up

- [x] 5.1 Run `make test-kit`, `make test`, `make lint` and `openspec validate --all --strict`, and verify all four pass. Before archiving, check that `weather-provider` is archived first, so `weather-data` exists in `openspec/specs/`.
- [x] 5.2 Run `make spec-coverage CHANGE=weather-outage-rest` and verify it passes, so every scenario in this change links to a test.
