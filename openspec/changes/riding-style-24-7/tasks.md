# Tasks

Every test that proves a scenario links to it with `// Scenario: <capability>: <scenario name>` on the line above the test.

## 1. Engine

- [x] 1.1 Add `RideWindow.allDay(weekdays:)`, `isAllDay` and `midnight`. Make `interval(of:on:)` end a 24:00 window at the next midnight, and judge a whole-day window today from the current hour. Verify with VerdictEngine tests linking `ride-verdict: Midnight to midnight`, `ride-verdict: Window ending at midnight` and `ride-verdict: Late evening around the clock`.

## 2. Settings

- [x] 2.1 Add `RidingStyle.allTheTime` with `RideWindow.allDay()`. Verify with RiderSettings tests linking `rider-profiles: 24/7 preset` and `rider-profiles: All-day window`.
- [x] 2.2 Offer "24/7" on "How do you ride?" in `FirstRunView`, and an "All day" switch in `WindowEditor`. Verify with a SetupTests UI test linking `rider-profiles: Picking 24/7 in setup`, and `make build`.

## 3. Presentation

- [x] 3.1 Add `DisplayFormatter.windowRange` and "all day" in `timeRange`. Use them in Today, day detail and watch rows. Skip tonight's call on a whole-day day, and use "Clear until midnight" and "Clear around the clock". Verify with Presentation tests linking `verdict-display: 24/7 rider in the evening`, `verdict-display: 24/7 rider after midnight` and `verdict-display: 24/7 week`.
- [x] 3.2 Verify with a Presentation test linking `ride-notifications: 24/7 morning`, plus widget and watch tests for a 24/7 rider at night.

## 4. Wrap-up

- [x] 4.1 Run `make lint`, `make test-kit`, `make build` and `openspec validate --all --strict`, then SetupTests on the simulator. All must pass.
- [x] 4.2 Run `make spec-coverage CHANGE=riding-style-24-7` and `make spec-coverage CHANGE=rider-preferences`. Both must pass.
