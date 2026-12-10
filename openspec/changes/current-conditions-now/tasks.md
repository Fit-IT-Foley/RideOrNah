# Tasks

Every test that proves a scenario links to it with `// Scenario: verdict-display: <scenario name>` on the line above the test.

## 1. Data

- [x] 1.1 Add `NowConditions` to VerdictEngine, plus optional `now` to `PointForecast` and `SampleForecast` (default nil). Pass it through `ForecastStore.snapshot`. Fetch `.current` in `WeatherKitProvider` and map it in `ConditionMapper`. Verify with a WeatherData test that a cache entry encoded without `now` still decodes, and that a snapshot carries the center's `now`.

## 2. Today

- [x] 2.1 Make `TodayPresenter.current` prefer the center's `now` within the 60-minute rule, value by value, keeping rain chance from the hour. Verify with Presentation tests linking `verdict-display: Current hour values`, `verdict-display: Measured now` and `verdict-display: Old reading`.

## 3. Wrap-up

- [x] 3.1 Run `make lint`, `make test-kit` and `openspec validate --all --strict`, then Today's UI tests on the `RideOrNah iOS 26` simulator. All must pass.
- [x] 3.2 Run `make spec-coverage CHANGE=current-conditions-now`. It must pass.
