# Proposal

## Why

TestFlight feedback:
- 9 Dec 2026: "you should also be able to adjust the look ahead feature so if I wanna look ahead 12 hours or 24 hours, I can do that with live rader".
- 10 Dec 2026: "the time bar should be able to look ahead too" (on Live radar).

Live radar's time bar runs from 60 minutes back to Latest, because it shows observed rain. Looking ahead means switching to Quick glance, and the rider has asked twice to do it in Live radar.

No free service offers forecast radar imagery for North America: the three radar services show observed rain only. The app already holds hourly forecast verdicts for every ride area, though, and Quick glance draws them.

## What Changes

- Live radar's time bar continues past Latest, one stop per hour, for the next 12 or 24 hours. The rider picks 12 or 24 hours in Settings, next to the other Live radar choices; the default is 12 (owner decision, 15 Dec 2026).
- At a forecast stop, the map shows each ride area's forecast verdict and temperature for that hour, like Quick glance, labelled as a forecast. No rain imagery is drawn there. Storm paths keep their 30-minute estimate and aren't drawn past it.
- Play runs through the observed hour and then the forecast hours.
- Forecast stops use the forecast the app already has: no new radar or WeatherKit requests.
- Not in this change:
  - Forecast rain imagery, which needs a new data source (for example NOAA's gridded forecasts, US only).
  - Changing the step of the forecast stops: they stay hourly, because WeatherKit's forecast is hourly. The step for past rain (15 min, 30 min or 1 hour) is a separate Live radar setting, built in its own change.
  - Which view Radar opens on.
  These stay owner decisions in the TestFlight ledger.

## Capabilities

### New Capabilities
- None.

### Modified Capabilities
- `live-rain`: Live radar looks ahead 12 or 24 hours on its time bar, as the rider chooses.

## Impact

- Code: `RadarTimePanel`'s Live radar strip gains forecast stops, `RainController` gains a forecast stop index, and `LiveRadarPresenter` labels the stop. Ride areas come from the existing `RadarPresenter` hours.
- Requests: none added.
- Privacy: none.
