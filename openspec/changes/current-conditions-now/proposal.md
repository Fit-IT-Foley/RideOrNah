# Proposal

## Why

TestFlight feedback (9 Dec 2026): "the weather channel app says it's 35 right now but the ride or nah app says 27, why is this different?" Today's "Air now" and "Feels like" show the hourly forecast for the start of the current hour. At 9:52 AM on a warming morning, that's the 9:00 forecast, several degrees behind what it is outside. The rider reads "now" and sees a figure up to an hour old by design. Some gap to other weather apps will always remain, because they use different sources. But this one is ours.

## What Changes

- The forecast request for the evaluation location also asks WeatherKit for current conditions, in the same request.
- Today's "Air now" and "Feels like" show current conditions when they were measured in the last 60 minutes. Otherwise they fall back to the current hour's forecast, as today. Rain chance stays the current hour's forecast, because current conditions carry no chance.
- Verdicts don't change: they still judge forecast hours.
- Not in this change: refreshing more often than once an hour in the foreground. The feedback asked for "at least once every 30 min", which would double foreground WeatherKit requests. That's a cost decision for the owner.

## Capabilities

### New Capabilities
- None.

### Modified Capabilities
- `verdict-display`: Current conditions show measured values when recent.

## Impact

- Code: `WeatherKitProvider` adds `.current` to the center point's request. `PointForecast` and `SampleForecast` gain optional current conditions, and older caches decode without them. `TodayPresenter` prefers them.
- Privacy: none. The same rounded coordinate goes to WeatherKit.
- WeatherKit requests: none added. Current conditions ride on the existing request for the evaluation location, one request with one more dataset.
