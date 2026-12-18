# Tasks

## 1. Hourly point verdicts in the engine

- [x] 1.1 Add public `PointHour` and `PointHourGrid` and `VerdictEngine.pointHours(_:in:)`. It runs `Evaluator.evaluate(hours:)` once and applies `HoursResult.verdict(for:hours:)` per position and hour, with breaches from `merge`. Verify with Swift Testing in the VerdictEngine tests, linking `ride-verdict: One point's hour`, `ride-verdict: Wet roads at one point`, `ride-verdict: Point without data for an hour`, `ride-verdict: Alert at a point without data` and `ride-verdict: Hour outside the ride windows`.
- [x] 1.2 Apply freshness per hour in `pointHours`: today's hours expire after 12 hours and later days' after 24. Verify with tests: a 13-hour-old forecast makes today's hours Unknown and leaves tomorrow's evaluated, and a 25-hour-old one makes both Unknown.
- [x] 1.3 Document `pointHours` in `Sources/VerdictEngine/README.md`. Verify the README's example matches the test fixture's call.

## 2. Area shapes

- [x] 2.1 Add `SampleArea` and `SampleLayout.areas(center:radius:)`: a 128-sided disc clipped by the perpendicular bisectors in a local flat plane, from exact sample points. Verify with WeatherData tests that each area contains its own point, that the areas' combined area matches the disc within 1%, and that the center octagon's sides sit at half the radius at 40 km. Link `ride-radar: Nine areas at the default radius`. At 160 km, also check that the inner-ring boundaries sit at 40 km and 120 km, linking `ride-radar: Seventeen areas at a large radius`.
- [x] 2.2 Add `SampleLayout.nearestPosition(to:among:)`, which returns nil outside the radius. Verify with tests: a coordinate inside the W cell maps to the outer W ring position, and one beyond the radius returns nil.

## 3. Fixture weather

- [x] 3.1 Add the DEBUG `FixtureProvider.Scenario.westEveningFront`:
  - The W point has gusts over 30 mph (48 km/h) from 16:00 to 17:00, and rain chance of 70% or more from 17:00 to 23:00.
  - The NW point has rain chance of 70% or more from 18:00.
  - Every other point is dry and calm.
  
  Verify with a FixtureProvider test, and check that the five existing scenarios are unchanged.

## 4. Radar content

- [x] 4.1 Add `RadarPresenter` and `RadarContent` with the timeline:
  - Which day it shows (today, or tomorrow from 00:00 to 23:00 after today's `DayStatus` ends riding).
  - The opening hour (current hour; tomorrow's first window start, else sunrise, else 00:00).
  - Each hour's `rideCount` and `areaCount`, `inRideWindow`, `beforeSunrise` and `afterSunset`, and its spoken label.
  
  Verify with Presentation tests linking `ride-radar: Ride window hours on the timeline`, `ride-radar: Ride areas per hour` and `ride-radar: Timeline after the last ride`.
- [x] 4.2 Add the areas at an hour to `RadarContent`: short label, name (with the distance for ring areas at 50 mi (80 km) and above), verdict word, reason rows in rider units or "Nothing breaks your limits", and the VoiceOver label. Verify with tests linking `ride-radar: Scrubbing to the evening commute` (`westEveningFront`, 17:00), `ride-radar: Reasons for an area`, `ride-radar: Radar with a local radius`, `ride-radar: Nine areas at the default radius` and `ride-radar: Seventeen areas at a large radius`.
- [x] 4.3 Add the clear line at an hour:
  - "Clear to the …", "Clear here and to the …", "Clear everywhere within …", "Clear only here" or "Nowhere is clear".
  - A direction counts only when every area in it is Ride.
  
  Verify with tests linking `ride-radar: Clear directions at an hour` and `ride-radar: Clear directions at a large radius`.
- [x] 4.4 Add the states, reusing `TodayPresenter`'s freshness line, notes and Unknown texts:
  - partial ("Couldn't check the southwest")
  - stale after 3 hours
  - expired, with the Refresh action
  - offline with and without a cache
  - budget paused
  
  Verify with tests linking `ride-radar: Direction that failed to load`, `ride-radar: Radar with an outdated forecast` and `ride-radar: Radar offline without a forecast`.

## 5. Theme and design docs

- [x] 5.1 Add the area style tokens to `Theme.swift`, matching the canvas:
  - Ride: accent fill at 34% with an accent edge.
  - Maybe: design.md's plain-fill version of the hatching, a light accent fill with an accent edge, noted in `docs/design-system.md`.
  - Nah: `nah` fill at 30%.
  - Unknown: no fill and a dashed edge.
  - The selected area: an `ink` outline.
  
  Verify with the Radar screen's legend, which draws all four verdict styles, on the `RideOrNah iOS 26` simulator.
- [x] 5.2 Update `docs/design-system.md`:
  - Add the three Radar boards to the source list.
  - Change the tab bar to Today, Week, Radar, Alerts.
  - Add a Radar entry for the area styles, the map labels and the hour strip.
  
  Verify the doc names every Radar board on the canvas.

## 6. Radar screen

- [x] 6.1 Add `AppTab.radar` between `.week` and `.alerts`, a `RadarView` shell, and `LockedCard(title: "Radar")` while `forecast.isLocked`. Verify with UI tests linking `ride-radar: Opening the Radar tab` (fixture `clearDay`, `-fixedNow` at 08:20, 25 mi: nine areas, 8 AM selected) and `subscription: Radar without access`.
- [x] 6.2 Move Today's profile, location and radius chips into a shared view used by Today and Radar. Verify with a UI test linking `ride-radar: Profile switched on Today`, and check that the existing Today UI tests still pass.
- [x] 6.3 Keep `radar`, `radarAreas` and `radarPoints` on `ForecastController`, rebuilt in `evaluate()` and, while Radar is open, at the top of each hour. Verify with an app unit test in `RideOrNahTests` whose fake clock crosses 09:00 and moves the timeline's first hour to 9 AM.
- [x] 6.4 Draw the map:
  - `MapPolygon` per area and a dashed `MapCircle`.
  - Area buttons over the map with direction and pill, placed through `MapReader`, with direction labels hidden below a zoom threshold.
  - Tap selection through `MapReader` and `nearestPosition`.
  - A camera fitted to the radius, with pan and zoom only.
  
  Verify with a UI test linking `ride-radar: Area read aloud` (`westEveningFront`, 18:00, NW button's label names the direction, 6 PM, Nah and rain).
- [x] 6.5 Add the hour control: a drawn strip and thumb moved by dragging, with a `Slider` over hour indices as its accessibility representation and the spoken label as its value, the bars sharing the thumb's centers, ride-window ticks, the before-sunrise and after-sunset band, and a selection haptic. Verify with a UI test that moves the slider to 5 PM with `westEveningFront` and sees the W area's label say Nah. Also verify with an app unit test that every hour is built after one refresh and the snapshot doesn't change while hours are read, so selecting hours makes no forecast request.
- [x] 6.6 Add the screen's remaining parts:
  - the reasons card
  - the clear line
  - the freshness line and notes
  - the Unknown card with its action
  - pull to refresh with "Already up to date"
  - `WeatherAttributionView` at the end
  
  Verify with a UI test linking `ride-radar: Radar attribution`, and an app unit test linking `ride-radar: Radar right after Today`: a foreground refresh a minute after Today's leaves the forecast's fetch time unchanged, so nothing was refetched.

## 7. Privacy and checks

- [ ] 7.1 Change the Apple Maps line in `docs/privacy-policy.md` to cover map display: Apple Maps sees the map area you view, as well as place searches. Verify the published policy text matches before release, as `docs/privacy-policy.md` describes.
- [ ] 7.2 Run a simulator check on `RideOrNah iOS 26` and `RideOrNah iOS 27`:
  - Compare the screen with the canvas's Radar boards (today, 100 mi, Local, and the four states) at the largest Dynamic Type size.
  - Pick the tab's SF Symbol and record it in `docs/design-system.md`.
- [ ] 7.3 (needs Developer Program) On a real iPhone with live WeatherKit, open Today and then Radar. Confirm on the debug weather screen that the request count doesn't change, and that the map shows Apple Maps tiles in dark mode.

## 8. TestFlight feedback, 2026-12-09

- [x] 8.1 Give `RadarArea` a `temperature` from the point's forecast hour, nil when it's missing or the forecast is too old, and add it to `spoken` after the verdict. Show it under each area's verdict pill on the map, in both Radar views. Verify with Presentation tests linking `ride-radar: Temperature on each area`, `ride-radar: Temperature in metric` and `ride-radar: Area without a temperature`, and re-run the Radar UI tests.

## 9. TestFlight feedback, 2026-12-16

- [x] 9.1 Replace the profile, location and radius chips with the read-only line from `settings-owns-pickers`, so they change only in Settings. Rename the "Profile switched on Today" scenario and its test to "Profile switched in Settings". Verify with a UI test linking `ride-radar: No pickers on Radar` and the app test linking `ride-radar: Profile switched in Settings`.
- [x] 9.2 Move the verdict key into the map (feedback: "put the ride maybe not and can't tell icons at the top embedded inside the map"). Draw it as a glass row under the layer chips whenever the map shows ride areas, with `radar.key` and a spoken label naming all four. Give the map the same top inset in both views, so the key coming and going never moves the map. Keep the hour strip's marks in a timeline key card after the map, as `radar.hourKey`. Verify with a UI test linking `ride-radar: Key on the map`: the key sits inside `radar.map`, below the layer chips, and the Storm paths chip still toggles.

## 10. Wrap-up

- [x] 10.1 Run `make test-kit`, `make test` and `openspec validate --all --strict`, and verify all three pass.
- [x] 10.2 Run `make spec-coverage CHANGE=ride-radar` and verify it passes, so every scenario in this change links to a test.
