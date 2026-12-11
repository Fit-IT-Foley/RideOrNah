# Proposal

## Why

TestFlight feedback (10 Dec 2026, 7:39 PM): "this should never say "done" it should always tell me whether or not to ride". After sunset, or once today's ride windows are over, Today shows "DONE." with "No daylight left today". A rider with the app open in the evening gets no call at all. The owner decided (11 Dec): make calls until 2 AM while the app is open, and keep the only notification as today's call at the time the rider sets.

## What Changes

- After today's daylight or ride windows are over, Today shows tonight's call: Ride, Maybe or Nah for the hours from now until 2 AM, darkness included, judged with the rider's limits like a ride window. It's labelled "Tonight's call", says "Clear until 2 AM" for Ride or names the worst breach, and lists that night's reasons.
- From midnight until 2 AM, Today shows tonight's call for the hours left until 2 AM, with the coming day's call beside it as "Later today".
- From 2 AM, Today shows the daytime call as now.
- Today never shows "DONE" while there is a forecast.
- Not changed: notifications (still today's daytime call, at the rider's set time), widgets, the watch, the week view and the verdict engine. The engine still reports "no daylight remaining" for today. Today asks it to judge the night hours as a range.

## Capabilities

### New Capabilities
- None.

### Modified Capabilities
- `verdict-display`: Today shows tonight's call instead of "Done" after dark and until 2 AM.

## Impact

- Code: `TodayPresenter` gains `tonightRange`, `tonight(outlook:input:)` and the night content. `TodayContent` gains `callLabel` and `tomorrowLabel`. `ForecastController.today` passes tonight's call. `TodayView` and `TomorrowCard` show the labels.
- WeatherKit requests: none added. The night hours are already in the hourly forecast the app fetches.
- Privacy: none.
