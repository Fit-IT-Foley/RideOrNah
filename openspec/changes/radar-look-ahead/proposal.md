# Proposal

## Why

TestFlight feedback:
- 9 Dec 2026: "you should also be able to adjust the look ahead feature so if I wanna look ahead 12 hours or 24 hours, I can do that with live rader".
- 10 Dec 2026: "the time bar should be able to look ahead too" (on Live radar).

Live radar's time bar runs from 60 minutes back to Latest, because it shows observed rain. Looking ahead means switching to Quick glance, and the rider has asked twice to do it in Live radar.

No free service offers forecast radar imagery for North America: the three radar services show observed rain only. The app already holds hourly forecast verdicts for every ride area, though, and Quick glance draws them.

## What Changes

- Live radar's time bar continues past Latest into the next 12 hours, one stop per hour (+1 h … +12 h).
- At a forecast stop, the map shows each ride area's forecast verdict and temperature for that hour, like Quick glance, labelled as a forecast. No rain imagery is drawn there. Storm paths keep their 30-minute estimate and aren't drawn past it.
- Play runs through the observed hour and then the forecast hours.
- Forecast stops use the forecast the app already has: no new radar or WeatherKit requests.
- Not in this change:
  - Forecast rain imagery, which needs a new data source (for example NOAA's gridded forecasts, US only).
  - Choosing how far ahead (12 or 24 hours) or the step size (15 minutes, hourly).
  - Which view Radar opens on.
  These stay owner decisions in the TestFlight ledger.

## Capabilities

### New Capabilities
- None.

### Modified Capabilities
- `live-rain`: Live radar looks ahead up to 12 hours on its time bar.

## Impact

- Code: `RadarTimePanel`'s Live radar strip gains forecast stops, `RainController` gains a forecast stop index, and `LiveRadarPresenter` labels the stop. Ride areas come from the existing `RadarPresenter` hours.
- Requests: none added.
- Privacy: none.
