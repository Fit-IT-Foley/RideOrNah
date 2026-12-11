# Tasks

Every test that proves a scenario links to it with `// Scenario: verdict-display: <scenario name>` on the line above the test.

## 1. Today

- [x] 1.1 Add `TodayPresenter.tonightRange` and `tonight(outlook:input:)`, `TodayContent.callLabel` and `tomorrowLabel`, and the night content in `TodayPresenter.content(…, tonight:)`. Verify with Presentation tests linking `verdict-display: Done for today`, `verdict-display: Call after dark`, `verdict-display: Call after midnight` and `verdict-display: Daytime call from 2 AM`.
- [x] 1.2 Pass tonight's call from `ForecastController.today`, and show `callLabel` in `TodayView` and `tomorrowLabel` in `TomorrowCard`. Verify with `make build` and Today's UI tests.

## 2. Wrap-up

- [x] 2.1 Run `make lint`, `make test-kit` and `openspec validate --all --strict`, then Today's UI tests on the `RideOrNah iOS 26` simulator. All must pass.
- [x] 2.2 Run `make spec-coverage CHANGE=tonight-call`. It must pass.
