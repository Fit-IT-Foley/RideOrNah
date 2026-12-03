# Design

## Context

The visual design comes from the design session held on 2026-12-02: the "Radar — where and when to ride" row on the Ride or Nah page of the design canvas (`docs/design-system.md`). Its boards are:
- **Radar — today**, an interactive phone screen.
- **Radar map — 100 mi (17 areas) and Local.**
- **Radar — missing data, and tomorrow**: four states.

See proposal.md for why the tab exists and what was decided.

What already exists:
- **The engine already checks every point and hour.** `Evaluator.evaluate(hours:)` (`VerdictEngine.swift`) runs `FactorRules.evaluate(_:at:lookup:)` for every hour at every sample position, adding alert findings and recording hour/position pairs that lack core values. `HoursResult.verdict(for:hours:)` already turns one position's findings into Nah, Unknown, Maybe or Ride. Both are internal. The public API (`outlook(for:)`, `evaluate(range:in:)`) only returns day, window and range results, and its day direction verdicts merge the inner and outer ring of a direction.
- **Freshness is judged per day.** `freshness(isToday:)` treats today as expired after 12 hours and later days after 24.
- **Sample points.** `SampleLayout.points(center:radius:)` (WeatherData) returns center-first, clockwise points. Each has an exact and a rounded coordinate. The great-circle `destination` helper is internal.
- **What Today renders.** `ForecastController` holds the `ForecastSnapshot` and the evaluated outlook, and re-evaluates without fetching through `evaluate()`. `TodayPresenter` in the Presentation target turns that into `TodayContent`, using `DisplayFormatter` and `Phrases` for rider-unit wording. All of it is tested with `swift test`.
- **Maps.** MapKit appears only in place search and the pin-drop picker. No screen draws overlays yet.

## Goals / Non-Goals

**Goals:**
- Areas, verdicts, timeline counts and every sentence on the screen are computed in RideOrNahKit and tested with `swift test`. The SwiftUI screen only draws them.
- An area's verdict is the same function of the same data as Today's: one engine pass, no second rule set.
- Moving the slider is instant and never touches the network or re-runs the engine.

**Non-Goals:**
- Live precipitation imagery. It's its own change (see proposal.md).
- Showing what lies between sample points, smoothing area edges, or animating through the hours.
- Reusing the map on widgets or the watch.

## Decisions

### One public engine call for a grid of hourly point verdicts
Add `VerdictEngine.pointHours(_ hours: [Date], in input: EvaluationInput) -> PointHourGrid`.
- **How it works:** it runs `Evaluator.evaluate(hours:)` once. For each hour and position, it applies `HoursResult.verdict(for: [position], hours: [hour])`. It then applies freshness to that hour: an hour on today's date uses the today threshold, and any later hour uses the later-days threshold.
- **What the grid holds:** `PointHourGrid` keeps a `PointHour` (`verdict`, `breaches: [Breach]`, built with the existing `merge`) for each hour and position, plus each position's `isMissing` flag.
- **Why reuse `HoursResult.verdict`:** it keeps the order Today uses: a hard finding means Nah, then missing data means Unknown. That's why the spec now says a severe alert still makes a point without data Nah.
- **Why not call `evaluate(range:)` once per hour and point?** That would mean up to 24 × 17 separate engine passes. Each pass would also re-run the alert and wet-road lookups, and they would merge every point together.

### Area shapes are nearest-point cells, computed in WeatherData
Add `SampleLayout.areas(center:radius:) -> [SampleArea]`. Each area has its position, its exact point, and a closed `[GeoCoordinate]` boundary. It sits next to `destination`, so the great-circle math stays in one place.
- **How the boundary is computed:** project into a local flat plane around the center, start from a 128-sided polygon of the radius, and clip it by the perpendicular bisector to every other point (Sutherland–Hodgman). Then project back.
- **What the shapes come out as:** for the fixed layout, the cells are a center octagon and ring segments, as drawn on the canvas.
  - At a 25 mi (40 km) radius the octagon's sides sit at half the radius.
  - At 50 mi (80 km) and above, the inner-ring cells run from a quarter to three quarters of the radius, and the outer cells run from there to the edge.
- **Tapping the map:** `SampleLayout.nearestPosition(to:among:)` maps a tapped coordinate to its area. Nearest point and cell membership are the same thing, so the app needs no polygon hit-testing.
- **Why not draw wedges in screen space, like Today's compass?** Shapes in coordinates stay correct as the rider pans and zooms, and they come straight from the spec's "closer to its own sample point than to any other".

### The Presentation target owns the screen's content
Add `RadarPresenter` → `RadarContent`, beside `TodayPresenter`, reusing `DisplayFormatter`, `Phrases` and `VerdictWords`.
- **Which day:** today, unless today's `DayStatus` is `noRideWindowsRemaining` or `noDaylightRemaining`. In that case it shows tomorrow from 00:00 to 23:00, labelled as tomorrow.
- **Opening hour:** the current hour today. For tomorrow, the first ride window's start hour, else the sunrise hour, else 00:00.
- **Hours:** for each hour, `rideCount` and `areaCount`, `inRideWindow` (the hour overlaps one of that day's windows), `beforeSunrise`/`afterSunset`, and a spoken label such as "5 PM, ride window, after sunset, 8 of 9 areas Ride". Sunrise and sunset are exposed too, so the view can shade from the exact minute.
- **Areas at an hour:** for each area, the short label ("HERE", "N"), the name ("North", or "North, 100 mi" for the outer ring), the verdict word, reason rows (`Phrases.reasonTitle`/`reasonLimit`) or "Nothing breaks your limits", and a VoiceOver label giving the direction, hour, verdict and reasons.
- **Clear line at an hour:**
  - "Clear to the …" or "Clear here and to the …", via `formatter.directionList`.
  - "Clear everywhere within …", "Clear only here", or "Nowhere is clear".
  - A direction counts only when every area in it is Ride.
  - Local shows "Clear here" or the one verdict word.
- **States:** the freshness line, the notes (offline, budget paused, "Couldn't check the southwest") and the Unknown causes all reuse `TodayPresenter`'s texts, so the two screens say the same thing.

### The app computes once, and the slider only indexes
`ForecastController` keeps `radar: RadarContent?`, with the map's `radarAreas` and `radarPoints`, next to `outlook`. `rebuildRadar()` builds them from the snapshot, the active profile, today's radius and `clock()`.
- **When it rebuilds:** every time `evaluate()` runs, which is after each refresh and on profile and day changes, and when locking or losing the place. While the Radar screen is open, it also rebuilds at the top of each hour: a task sleeps until the next hour boundary, so the timeline always starts at the current hour.
- **Why not a separate model object?** The controller already owns every input and every moment they change, so a second object would only duplicate that wiring.
- **Selection:** the selected hour and area are view state. Changing them reads from the content already built.
- **Cost:** a rebuild is at most 24 hours × 17 points of `FactorRules`, so it can run on the main actor.

### SwiftUI `Map` with polygons and annotation buttons
- **Overlays:**
  - `MapPolygon` per area.
  - `MapCircle` for the radius, with a dashed stroke.
  - A real `Button` per area, laid over the map at the coordinate `MapReader` converts to screen points and moved as the camera changes: a direction label over a mini verdict pill. The button does selection and carries the VoiceOver label. These are plain SwiftUI views over the map rather than `Annotation`s, so VoiceOver and UI tests reach them like any other button.
  - A tap anywhere else inside the radius selects through `MapReader` and `nearestPosition`.
- **Map style:** `.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll)` under the app's dark scheme.
- **Camera and gestures:** the camera fits the radius circle. Interaction is limited to pan and zoom, so north stays up and the compass labels stay true.
- **Area styles:** new Theme tokens, so screens don't hard-code them:
  - Ride: accent fill at 34% with an accent edge.
  - Maybe: a light accent fill (12%) with a 1.5 pt accent edge. This is the fallback from the canvas's hatching, chosen up front: MapKit overlays take a plain fill.
  - Nah: `nah` fill at 30%.
  - Unknown: no fill and a dashed white edge.
  - The selected area gets a 2.5 pt `ink` outline.
- **Why not a custom map image?** Apple Maps gives riders real roads and towns, which is the point of "where". It's already an allowed destination.

### Hour control: a Slider with a drawn bar strip
- **The control:** the strip, track and thumb are drawn with SwiftUI shapes and moved with a drag, so bars and thumb share exact centers. A system `Slider`'s thumb size isn't ours to set, so it can't line up with the bars. For VoiceOver, `accessibilityRepresentation` swaps in a real `Slider` over the hour indices (step 1), whose value is the spoken hour label, so the adjustable action still comes for free.
- **The strip:** one bar per hour, its height scaling with `rideCount`, the selected bar at full opacity. Under it sit ride-window ticks and a shaded band before sunrise and after sunset.
- **Feedback:** each hour change plays a selection haptic.
- **Why not a scrolling row of hour buttons?** Hours wider than 44 pt don't fit on one screen, and the bar strip loses its point if it scrolls.

### The tab, chips and gating reuse Today's pieces
- **The tab:** `AppTab` gains `.radar` between `.week` and `.alerts`.
- **Chips:** Today's profile, location and radius chips move into a shared view used by both screens. They already write through `AppModel.update`, so a change on either screen shows on the other.
- **Refresh:** the tab calls `forecast.refresh(.foreground)` on appear, and pull-to-refresh calls the manual rule. Both reuse the cache, so opening Radar after Today makes no request.
- **Gating:** while `forecast.isLocked`, the screen shows `LockedCard(title: "Radar")` with no map verdicts. Opening it presents the paywall, as other gated features do.
- **Attribution:** `WeatherAttributionView` ends the scroll stack, as on every weather screen.

### A fixture scenario for directional evening weather
`FixtureProvider` gains `westEveningFront` (DEBUG). It brings rain at the W point from 17:00, gusts at the W point from 16:00 to 17:00, and dry weather elsewhere. Spec scenarios such as "Scrubbing to the evening commute" can then run end to end with no network. The existing five scenarios stay as they are.

## Risks / Trade-offs

- [MapKit overlays take plain fills, not the canvas's hatching] → Maybe uses a lighter accent fill with a solid accent edge. Every area also has its verdict word, so color is never the only signal.
- [Labels crowd at large radii: the outer cells at 100 mi are about 25 mi deep] → Below a zoom threshold the direction label hides and only the pill shows. Pinch-zoom is allowed, and the reasons card always names the selected area in full.
- [Some areas fall over water, such as west of a coastal rider] → The area still shows its own point's forecast, which is the honest answer for that point. Nothing is masked or moved.
- [Map tiles need a connection, while the overlays come from cached forecasts] → Offline with a cached forecast, the areas still draw over whatever map Apple has cached. With nothing cached, the screen shows the offline state, not an empty map.
- [Apple Maps sees the region the rider views] → It's already an allowed destination, and no app data goes with the tile requests. The privacy policy gains a map-display line next to place search.
- [The flat-plane projection drifts near the poles] → At most 160 km out, the error is far below what the areas show. Coordinates are clamped to ±85° latitude.
- [Weather requests] → None added. The radar reads the same snapshot as Today and refreshes only under `weather-data`'s foreground and manual rules.

## Migration Plan

Additive. The new tab appears in the next build, and no stored data changes. Rollback is removing `.radar` from `AppTab` in a point release.

## Open Questions

- Which SF Symbol fits the canvas's ring-and-sweep tab icon best. `scope` is the first candidate. It's settled in the simulator check, and nothing else depends on it.
