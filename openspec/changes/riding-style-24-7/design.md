# Design

## Context

`RidingStyle` has three presets. Anytime has no windows, and the engine judges a day without windows from sunrise to sunset. `RideWindow` stores minutes after midnight, and `WindowValidator` already accepts an end of 1440 (24:00). But the engine's `interval(of:on:)` sets the end with `bySettingHour: 24`, which fails, so a window ending at midnight was dropped.

## Decisions

- **A window, not a flag.** 24/7 is `RideWindow.allDay()`: weekdays 1–7, 00:00 to 24:00. No new stored field, so stored profiles, iCloud sync and the watch payload keep their shape. Everything that reads windows (notification days, the watch, widgets, the radar's ride-window hours) works without special cases.
- **Midnight ends.** `interval(of:on:)` maps an end of 1440 to the next day's start of day, so DST days get 23 or 25 hours.
- **Today's hours.** A window that covers the whole day counts only hours that haven't ended, like daylight on a day without windows. Other in-progress windows keep counting their earlier hours, as now. The window doesn't end until midnight, so today always has a verdict.
- **No tonight's call on a 24/7 day.** `TodayPresenter.tonightRange` returns nil when today has a whole-day window. Today's call already covers the night until midnight, and after midnight a new 24/7 day starts.
- **Words.** `DisplayFormatter.timeRange` says "all day" for midnight to midnight, so sentences read "Ride: clear all day." `windowRange` says "All day" for row titles. Today's Ride summary is "Clear until midnight". The outlook row and the watch say "Clear around the clock".
- **Opportunities stay in daylight.** The glossary defines a ride opportunity as daylight hours, and suggestions are meant for planned daytime rides. A 24/7 day still gets them.
- **Profile editor.** Each window gets an "All day" switch that sets 00:00–24:00 and hides the time pickers. Turning it off sets noon to 1 PM, like a new window, because a time picker can't show 24:00.
- **Style raw value.** `allTheTime`, since a raw value can't start with a digit. The setup button's identifier is `firstRun.style.allTheTime`.

## Risks

- A 24/7 day is judged on many more hours, so it turns Maybe or Nah more often than a daylight day. That's what the rider asked for.
