# Tasks

## 1. LiveRain module: tiles, scale, coverage and services

- [x] 1.1 Add the `LiveRain` target and its `LiveRainTests` to `Packages/RideOrNahKit/Package.swift`, depending on `WeatherData`. Add `TileID` and `WebMercator`: tile for a coordinate, tile bounds, pixel coordinates, tiles covering a radius, and zoom per radius (8 up to 40 km, 7 at 80 km, 6 at 160 km). Verify with tests: Denver at z7 is tile (26, 48), and a 40 km radius at 45°N needs at most 9 tiles. Link `live-rain: Zooming in past radar detail` (the zoom never exceeds 8, about 0.6 km per pixel at 45°N).
- [x] 1.2 Add `RainScale`:
  - bands at 15, 20, 30, 35, 40, 45, 50 and 60 dBZ
  - the strength groups
  - Marshall–Palmer dBZ ↔ mm/h
  - key edge labels in in/h and mm/h

  Verify with tests linking `live-rain: Rain key in the rider's units` and `live-rain: Rain key in metric`.
- [x] 1.3 Add `RainCoverage`:
  - regions: contiguous US, Canada, Alaska, Hawaii, and Puerto Rico with the US Virgin Islands
  - `services(at:)`, in the order IEM → GeoMet → MRMS, skipping services that don't cover the point

  Verify with tests: Denver gives all three, Toronto gives GeoMet then MRMS, Anchorage gives MRMS only, and London gives none.
- [x] 1.4 Add `RainService` with each service's frame-list request and parser, tile request, credit and licence link. Verify with tests against responses captured on 2026-12-06:
  - IEM `n0q_0.json` gives 13 frames 5 minutes apart.
  - GeoMet's time dimension gives 6-minute frames.
  - MRMS query times are de-duplicated.
  - Tile URLs carry only the tile or bbox, layer and time.
  - An unparseable listing throws.

  Link `live-rain: Frame without a known time`.
- [x] 1.5 Add the decoders and `RainTile`:
  - IEM's N0Q color table, exact
  - GeoMet's 14 discrete classes, converted with Z = 200R^1.6
  - MRMS nearest color with a distance cap
  - rendering a tile's bands to a `CGImage` with a given palette

  Verify with tests linking `live-rain: One scale for every service`, and check that a transparent pixel is band 0.

## 2. Loading: frames, fallback, rest, budget and cache

- [x] 2.1 Add `RainTileCache` (directory per service and frame, purge over 2 hours) and `RainTileBudget` (2,000 per local day, its own keys). Verify with tests linking `live-rain: Old rain tiles deleted` and `live-rain: Rain budget and forecasts` (spending the rain budget leaves `RequestBudget` untouched).
- [x] 2.2 Add `RainFetching`, `RainServiceRest` and the `RainLoader` actor:
  - listings, choosing the first fresh service, keeping the freshest when every one is old
  - rest for 15 minutes or `Retry-After`
  - offline handling
  - stops 5 minutes apart, mapped to the newest frame at or before each

  Verify with Swift Testing over a scripted fetcher, linking:
  - `live-rain: Live radar in Alaska`, `live-rain: Live radar in Canada` and `live-rain: Live radar outside North America`
  - `live-rain: Silent switch in Canada`, `live-rain: Late frames in the US`, `live-rain: First rain service back` and `live-rain: Failed rain service rests`
  - `live-rain: Offline is not a rain service failure` and `live-rain: Every rain service failing`
- [x] 2.3 Add tile loading to `RainLoader`. It reads the cache first, reserves budget per request, and loads the newest frame alone unless older stops are asked for. Verify with tests linking:
  - `live-rain: Live radar opens on the newest frame`, `live-rain: Playing the last hour` and `live-rain: Playing the loop again`
  - `live-rain: Rain budget spent`
- [x] 2.4 Add `RainFixture`: synthetic listings and tiles for real request URLs, and the scenarios `storm`, `dry`, `lightOnly`, `old`, `offline`, `unavailable`, `iemDown` and `budgetSpent`, placed relative to the requested location. Verify with a test that `storm` decodes to light rain at the center and a heavy cell 13 mi (21 km) NW.

## 3. Storm cells and tracks

- [x] 3.1 Add `RainMosaic` (sampling bands by coordinate across tiles; the strongest band within a distance) and `StormCells` (8-connected components at band 4 or above, at least 6 pixels, with a dBZ-weighted centroid). Verify with tests on synthetic tiles: two separated blobs give two cells, and a 3-pixel blob gives none.
- [x] 3.2 Add `StormTracker`:
  - matching across frames within 110 km/h × Δt + 3 km
  - least-squares velocity
  - tracked at 3 or more frames over 10 minutes or more, stationary below 5 km/h
  - the 30-minute path cone with its 15-minute mark

  Verify with tests linking `live-rain: Storm path for a moving cell`, `live-rain: No path for a new cell` and `live-rain: No path for a stationary cell`.

## 4. Words: Live radar content and playback

- [x] 4.1 Add `LiveRadarPresenter` and `LiveRadarContent` to `Presentation`:
  - answer line, status chip, no-data card
  - stops with labels and spoken values
  - credit and key, Near you rows, and cell descriptions in the rider's units

  Verify with Presentation tests linking:
  - `live-rain: Rain near you`, `live-rain: Near you in metric`, `live-rain: Dry near you` and `live-rain: Only light rain nearby`
  - `live-rain: Moving back half an hour`, `live-rain: Old rain frame`, `live-rain: Rain offline with a recent frame`, `live-rain: Rain frame too old to show` and `live-rain: What each strength means`
  - `live-rain: Iowa Environmental Mesonet credit` and `live-rain: Environment Canada credit`
  - `live-rain: Live radar timeline read aloud`, `live-rain: Storm cell read aloud` and `live-rain: Unavailable radar read aloud`
- [x] 4.2 Add `RadarPlayback`: hour stepping that wraps, frame stepping that holds two ticks on the newest, and stopping on select. Verify with tests linking `ride-radar: Playing the day`, `ride-radar: Play wraps to the first hour` and `ride-radar: Selecting an hour stops playback`.

## 5. App: rain controller and network

- [x] 5.1 Add `URLSessionRainFetcher`: ephemeral, no cookies, no URL cache, 10 s timeout, and the app's User-Agent. Verify with an app-hosted test that a built request carries no cookie and the User-Agent, and that the session stores no cookies. Link `app-platform: What a radar service receives`.
- [x] 5.2 Add `RainController`:
  - the view and per-view layers in `UserDefaults`
  - visibility from the selected tab and `scenePhase`
  - one cancellable rain task, the 5-minute check, playback, cells and tracks, and selection
  - place names through Apple Maps reverse geocoding, with a fixture namer for debug

  Wire it in `RideOrNahApp` and `RootView`, with the debug `-rainSource fixture -rainScenario` arguments. Verify with app-hosted tests using the fixture fetcher, linking:
  - `live-rain: Radar opens on Live radar`, `live-rain: Switching views keeps the default` (both renamed in 10.1), `live-rain: Layers kept per view` and `live-rain: Live radar while locked`
  - `live-rain: Switching views stops playback`, `live-rain: Storm paths off`, `live-rain: Storm paths in Quick glance` and `live-rain: Selecting a storm in Near you`
  - `live-rain: Leaving the Radar tab`, `live-rain: App in the background with Live radar open`, `live-rain: Watching for newer frames`, `live-rain: Background refresh without rain` and `live-rain: Back to Radar within a frame`
  - `live-rain: Credit follows the rain service`, `live-rain: No rain, no rain credit`, `live-rain: Rain over a Ride area` and `live-rain: Areas work with every rain service down`

## 6. App: the redesigned Radar screen

- [x] 6.1 Add the view switch (Quick glance | Live radar), the answer line per view, the full-width map with layer chips along its top, and the status chip under them. Ride areas, storm paths and roads apply per view. Keep the `radar.hour`, `radar.area.*`, `radar.clear` and `radar.map` identifiers. Verify that the existing ride-radar UI tests pass unchanged.
- [x] 6.2 Draw rain, Live radar's area outlines and storm paths on a canvas over the map through `MapProxy`. Add storm-cell buttons (48×48 pt) with a dashed selection ring, the YOU marker (hidden while ride areas show), a north arrow and a 10 mi (16 km) scale bar. Verify with a UI test on the `storm` fixture linking `live-rain: Opening Live radar`: rain is shown, with the observed time and the Iowa credit.
- [x] 6.3 Move the timeline into a glass panel inside the map:
  - Play/Pause, the big time, the note and the summary
  - Quick glance's hour strip with Play
  - Live radar's 13-stop strip, with bars in band colors, the `−60m … Latest` ticks and a spoken value

  Verify with UI tests: Play in Quick glance moves the hour and Pause stops it; Live radar's slider reads the latest time. Re-run the ride-radar UI tests.
- [x] 6.4 Add the rain key card and the Near you card (tappable rows synced with the map, hidden without radar), then the credit line and the Apple Weather mark. Add the no-data card in the map, which disables Play and the slider. Verify with UI tests linking `live-rain: Near you without radar` (`offline` fixture) and `live-rain: Live radar outside North America` (`unavailable` fixture). Also check that the `storm` fixture shows "Heavy rain · 13 mi NW" in Near you.

## 7. Platform, privacy and docs

- [x] 7.1 Declare Coarse Location (not linked, not tracking, app functionality) in `PrivacyInfo.xcprivacy`, and update `AppBundleTests` linking `app-platform: Manifest present in build`. Update the location purpose string so it no longer says Apple Weather only. Verify with `make test` (the app-hosted tests).
- [x] 7.2 Update `openspec/config.yaml`'s network-destination and privacy constraints to name the three radar hosts, for Radar's rain only. Then update `docs/privacy-policy.md`: the hosts, what they receive, and the date. Verify with `openspec validate --all --strict`.
- [x] 7.3 Update `docs/manual-checks.md`: "Network destinations" allows the three hosts while Radar shows rain, and "Privacy label" expects Coarse Location, not linked and not tracking. Verify with `make spec-coverage`.
- [ ] 7.4 At the next App Store submission, with the owner's OK, change the App Store privacy label and update the hosted privacy policy page in `fit-it-foley.github.io` (needs Developer Program). Verify that both match `docs/privacy-policy.md`.

## 8. TestFlight feedback, 2026-12-09

- [x] 8.1 Remove the Roads layer: drop `roads` from `RainController.Layers` and its defaults, the Roads chip and the canvas scrim, so the base map's roads always show. Stored layers that still carry `roads` keep decoding. Verify with a UI test linking `live-rain: Roads always shown`: neither view offers `radar.layer.roads`.
- [x] 8.2 Show the selected area's reasons in Live radar while ride areas are on, for the current hour, with the same `radar.reasons` card as Quick glance. Verify with a UI test on the `stormToTheNorth` fixture linking `live-rain: Reasons for an area in Live radar`.

## 9. TestFlight feedback, 2026-12-11

- [x] 9.1 Keep the radar up through brief service trouble (feedback: "the radar should never not load"). Retry a request once when it times out, can't connect or gets a server error. Rest a failed service for 2 minutes (15, or its retry time, only on a 429). Move to the next service as soon as tiles fail, and check again within 2½ minutes while every service fails. Add `iemTilesDown`, `tilesFail` and `blip` to `RainFixture`. Verify with LiveRain tests linking `live-rain: First rain service back`, `live-rain: Failed rain service rests`, `live-rain: One slow answer isn't a failure`, `live-rain: Rain service limiting the app` and `live-rain: Every rain service failing`, and RainController tests linking `live-rain: Rain tiles failing` and `live-rain: Every rain service failing`.

## 10. TestFlight feedback, 2026-12-16

- [x] 10.1 Open Radar on Live radar by default, and on the rider's chosen default each time the app starts. Add `RadarSettings` (default view, time step) to `Preferences`, decoded with defaults so older saves load, and kept on this device. `RainController` opens on it and stops remembering the last view used (`radar.view` is removed). `-radarView` still picks the opening view for one launch. Verify with RainController tests linking `live-rain: Radar opens on Live radar`, `live-rain: Switching views keeps the default` and `live-rain: Quick glance as the default view`, and a RiderSettings test linking `live-rain: Radar choices from an older version`.
- [x] 10.2 Add the Live radar section to Settings, with Radar default view (Live radar, Quick glance) and Time steps (15 min, 30 min, 1 hour). A change reaches `RainController` at once: a new default shows that view, a new step stops playback and goes to the newest stop. Verify with a UI test linking `live-rain: Radar choices in Settings` that picks Quick glance and 1 hour and sees both on Radar.
- [x] 10.3 Step Live radar's timeline at the chosen interval: `RainListing.stops(every:)` gives the past hour's stops, `LiveRadarPresenter` marks them (−60m … Latest), and Play and `loadLoop` use only those stops. Storm paths keep their own 30 minutes of 5-minute frames (`pathFrames`). 15 min is the default, the closest to the old 5-minute stops and with the same tick marks. Keep the latest stop's index in `LiveRadarPresenter.latestIndex`, so forecast stops can follow it later. Verify with a LiveRain test linking `live-rain: Playing the last hour`, Presentation tests linking `live-rain: Half-hour radar steps` and `live-rain: Hourly radar steps`, and a RainController test linking `live-rain: Hourly radar steps` that counts the frames a loop requests at each step: 5, 3 and 2, never more than before.
- [x] 10.4 Show the verdict key on the map in Live radar while ride areas are on (see `ride-radar` task 10.1). Verify with a UI test linking `live-rain: Verdict key in Live radar`.

## 11. Integration

- [x] 11.1 Simulator check with live services (no fixture), done 2026-12-06:
  - Live radar at the stubbed New York location showed live IEM rain with its credit during widespread rain. That run led to the stricter cell and track rules in design.md.
  - A live loader probe (not committed) decoded fresh frames from GeoMet at Toronto, MRMS at Anchorage and IEM at Denver.
  - The fixture screenshots were compared with the design board.
- [ ] 11.2 Run `make test-kit`, `make build`, `make test` and `openspec validate --all --strict`. All must pass.
- [ ] 11.3 Run `make spec-coverage CHANGE=live-rain-layer`. It must pass.
