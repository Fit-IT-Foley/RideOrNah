# Design

## Context

`VerdictEngine.outlook` gives today's `DayEvaluation` a status of `.noDaylightRemaining` or `.noRideWindowsRemaining` once nothing is left to judge in daylight or the ride windows. `TodayPresenter` turned that into "DONE". `VerdictEngine.evaluate(range:in:)` already judges any time range like a ride window (calendar rides use it), with no daylight limit.

## Decisions

- **Presentation, not engine.** The engine and its day statuses stay as they are, so notifications, widgets, the watch and the week keep their daytime meaning. `TodayPresenter.tonightRange(outlook:now:calendar:)` decides the night range, and `TodayPresenter.tonight(outlook:input:)` asks the engine to evaluate it. `ForecastController.today` passes the result to `content(…, tonight:)`.
- **The range.**
  - Before 2 AM: now until 2 AM today.
  - Later: now until 2 AM tomorrow, but only when today's status isn't `.evaluated`, that is, when daylight or the ride windows are over.
  - 2 AM comes from `Calendar.date(bySettingHour:)`, so DST nights work.
  - The range starts mid-hour, and the engine's `hourStarts` includes the current hour.
- **Content.**
  - The label is "Tonight's call".
  - The word comes from the range's verdict. The summary is "Clear until 2 AM" for Ride, otherwise the worst breach's summary. The note is "After dark · judged until 2 AM", and the reasons are the range's breaches.
  - The next card is tomorrow's row, or, between midnight and 2 AM, the coming day's row labelled "Later today".
  - Today's ended windows still list before midnight. After midnight they belong to a new day, so none list.
  - An Unknown night (missing hours, forecast too old) shows Today's usual Unknown card.
- **Why 2 AM.** The owner's cut-off. Past 2 AM the next morning's daytime call is the useful one.

## Risks

- The outlook is evaluated on refresh, so a status computed just before sunset holds until the next refresh or foreground. That's the same as the "Done" state before this change.
