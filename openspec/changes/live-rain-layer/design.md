# Design

## Context

- The Radar tab (`ride-radar`, shipped in #30) draws the ride radius on a SwiftUI `Map` (`RideOrNah/Radar/RadarMap.swift`):
  - one `MapPolygon` per area
  - area buttons placed over the map through `MapReader`
  - an hour strip (`HourScrubber`) in a card under it

  Its content comes from `RadarPresenter` in `RideOrNahKit/Presentation`, rebuilt by `ForecastController`. The camera allows pan and zoom only, so north stays up.
- SwiftUI's `Map` has no custom tile overlays. MapKit draws its own tiles only.
- The three services were probed from a Mac on 2026-12-06:
  - **Iowa Environmental Mesonet.**
    - `GET /data/gis/images/4326/USCOMP/n0q_0.json` returns `meta.valid`, the newest mosaic time. Mosaics come every 5 minutes.
    - `GET /cache/tile.py/1.0.0/ridge::USCOMP-N0Q-YYYYMMDDHHMI/{z}/{x}/{y}.png` (UTC) returns a 256 px Web Mercator RGBA tile for any of those times. The tile is sent with `max-age=300`.
    - Pixels use the exact colors of IEM's published N0Q lookup table (`/GIS/rasters.php?rid=2`): index i is −32 + 0.5(i−1) dBZ. Below about −16 dBZ, pixels are transparent.
    - Coverage is the contiguous US.
  - **MSC GeoMet.**
    - `GetCapabilities&layer=RADAR_1KM_RRAI` gives the time dimension as `start/end/PT6M`, which covers the last 3 hours.
    - `GetMap` takes `crs=EPSG:3857` with a tile's bbox, 256×256 and `TIME`.
    - The `Radar-Rain_Dis-14colors` style draws 14 discrete colors, one per rain-rate class from 0.1 to 200+ mm/h. Its default style blends colors and can't be decoded.
    - The North American composite covers Canada and the contiguous US.
    - `RADAR_1KM_RSNO` (snow) is a separate layer, and `GetMap` takes one layer at a time.
  - **NOAA MRMS** (`/eventdriven/rest/services/radar/radar_base_reflectivity_time/ImageServer`).
    - `query?…&outFields=idp_validtime&orderByFields=idp_validtime DESC` lists mosaic times every 6–8 minutes, about 2 hours back. Each time appears several times, once per region.
    - `exportImage?bbox=…&bboxSR=3857&imageSR=3857&size=256,256&format=png32&interpolation=RSP_NearestNeighbor&time=<ms>&f=image` returns a tile.
    - Its colors follow NWS reflectivity colors close to IEM's table, but they aren't identical.
    - It covers the contiguous US, Canada, Alaska, Hawaii, the Caribbean and Guam.
- Debug builds already swap in fixture weather and a fixed clock from launch arguments (`-weatherSource fixture -fixedNow …`). UI tests use the stub location (New York).

## Goals / Non-Goals

**Goals:**
- Keep all rain logic in a new `LiveRain` module in `RideOrNahKit`: services, coverage, frames, decoding, cache, budget, cells, tracks and the loader. Keep the words in `Presentation`. Both are tested with `swift test`.
- Keep the shipped Quick glance behavior and its tests intact while it moves into the new layout.
- Make one fetch path serve both live and fixture data, so UI tests exercise real decoding and fallback.

**Non-Goals:**
- Velocity, snow from GeoMet, a proxy or server, background prefetch, and smoothing or interpolating the radar.

## Decisions

### Module layout
- **`LiveRain`** (new target; depends on `WeatherData` for `GeoCoordinate`; uses Foundation, CoreGraphics and ImageIO only):
  - `RainService`, with each service's coverage, credit, frame-list request and parser, tile request and color decoder.
  - `RainCoverage`.
  - `TileID` and `WebMercator`, for tile maths.
  - `RainScale`, with the bands, strengths and Marshall–Palmer conversions.
  - `RainTile`, a decoded 256×256 grid of bands 0–8 that renders itself to a `CGImage` with a palette passed in.
  - `RainMosaic`, for sampling by coordinate.
  - `StormCells` and `StormTracker`.
  - `RainTileCache`, `RainTileBudget` and `RainServiceRest`.
  - `RainLoader`, an actor that ties them together through a `RainFetching` protocol and an injected clock.
  - `RainFixture`.
- **`Presentation`** gains `LiveRadarPresenter`. It builds `LiveRadarContent`: the answer line, status chip, no-data card, stops with labels and spoken values, Near you rows, key labels in the rider's units, credit, and cell descriptions. It reuses `DisplayFormatter`.
- **App:**
  - `RainController` (`@Observable`) owns view and layer choices, visibility, frames, the selected stop, playback, cells, selection and place names.
  - The Radar views are reworked: `RadarView`, `RadarMap` plus a rain canvas, `RadarTimePanel`, `FrameScrubber`, `RainKeyCard`, `NearYouCard` and `MapLayerChips`.
  - `URLSessionRainFetcher` handles the network.
- *Alternative considered:* rain logic in the app target. Rejected, because the project rule keeps logic testable on macOS.

### Drawing rain on the existing SwiftUI map
- Rain is drawn in a `Canvas` laid over the `Map`, positioned through `MapProxy`:
  - Because the camera is north-up with no pitch, each Web Mercator tile is an axis-aligned rectangle between `proxy.convert(northWest)` and `proxy.convert(southEast)`.
  - The canvas redraws on `onMapCameraChange(.continuous)`, as the area buttons already do.
  - Rain is drawn at 88% opacity, smoothed when a tile is enlarged.
- In Live radar, the canvas also draws area outlines when Ride areas is on (the `MapPolygon`s would sit under the rain), and storm paths. Area pills and storm-cell hit targets stay as SwiftUI buttons over the canvas.
- Quick glance draws its areas on the same canvas. A "Roads" layer that laid a ground-colored scrim over the base map was removed after TestFlight feedback on 2026-12-09: riders always want the roads, so the base map shows them in both views.
- The map is 600 pt tall inside the scrolling screen, so it zooms with a pinch only. A one-finger swipe scrolls the screen instead of panning the map, and the camera stays fitted to the radius. Zooming out loads the extra tiles it reveals.
- *Alternative considered:* rewriting the map as `MKMapView` with an `MKTileOverlay`. Rejected for this change, because it rewrites the shipped map and its UI tests to get a feature the canvas gives us. Revisit if panning performance on old devices suffers.

### One zoom per radius, enlarged when zooming in
- Tiles are requested at one zoom per radius: 8 for local and up to 40 km, 7 at 80 km, and 6 at 160 km. That's 0.6 km/px or finer at 45°N, which is already finer than the 1 km radar.
- Zooming in enlarges the same tiles. Panning or zooming out adds tiles at the same zoom for the frame on screen, up to 16 tiles per frame.
- The analysis set (cells, Near you and the strip's bars) is always the tiles covering the ride radius plus 10%. A local radius uses 16 km.
- *Alternative considered:* following MapKit's zoom. Rejected, because every zoom step would refetch every frame.

### Frames and stops
- Each service turns its listing into frame times, newest first.
- IEM's frames are derived from `meta.valid` at 5-minute steps back 60 minutes. Its mosaics are always available at minutes divisible by 5.
- MRMS times are de-duplicated: times within 2 minutes count as one, keeping the latest.
- The rider's time step (15, 30 or 60 minutes, `RadarSettings.Step`) sets the stops. Stop k (0…60/step) is `newest − (60 − k × step) min`, so 15 minutes gives 5 stops, 30 gives 3 and an hour gives 2. Each shows the newest frame at or before that time, with a 60-second tolerance.
- Why 15 minutes by default (TestFlight, 16 Dec): it's the closest choice to the old 13 stops every 5 minutes, with the same tick marks (−60m, −45, −30, −15, Latest), and a loop loads 5 frames instead of 13.
- `LiveRadarPresenter.latestIndex(step)` names the newest stop. Forecast stops after it (a later change) can extend the same timeline without moving the past stops.
- A listing is fetched when Radar appears and then at most every 5 minutes. It doesn't count as a tile, but it does go through the same rest and offline handling.
- A frame whose time can't be parsed makes the service fail.

### Decoding every service into one scale
- **IEM:** exact color → index lookup in the N0Q table, embedded as data, giving dBZ.
- **GeoMet:** exact color → rain-rate class from the legend: 99ccff 0.1–1, 0099ff 1–2, 00ff66 2–4, 00cc00 4–8, 009900 8–12, 006600 12–16, ffff00 16–24, ffcc00 24–32, ff9900 32–50, ff6600 50–64, ff0000 64–100, ff0099 100–125, 9933cc 125–200, 660099 200+ mm/h. Each class's geometric middle converts to dBZ with Z = 200R^1.6.
- **MRMS:** nearest color in the N0Q table by squared RGB distance, rejecting matches farther than 40. That's within about 2 dBZ, which is plenty for bands 5–10 dBZ wide.
- Band edges are 15, 20, 30, 35, 40, 45, 50 and 60 dBZ.
- `RainTile` keeps bands, not colors, so the analysis and the drawing share one source. The app passes the design palette (`Theme.rainBands`) when rendering.

### Storm cells and tracks
- **Cells** are 8-connected components of pixels at band 4 or above (35 dBZ), at least 25 pixels (about 5 km² at zoom 8, so speckle in widespread rain doesn't count), found in the analysis mosaic of each loaded frame. Each cell has:
  - a centroid weighted by dBZ
  - its strongest band
  - a strength
- **Tracking** goes back from the newest frame. Each cell matches the nearest cell in the previous loaded frame within `110 km/h × Δt + 3 km`, greedily by distance, with each earlier cell used once.
- A **track** needs 3 or more frames spanning at least 10 minutes. Its velocity is a least-squares fit of positions against time, in local east/north metres. A fit faster than 110 km/h, or whose positions stray more than 2.5 km (RMS) from it, isn't one cell moving: it gets no velocity and no path.
- The map draws storm paths and cell targets only for cells within the radius, the same ones Near you lists. Probed against live IEM data on 2026-12-06, during widespread rain over New York.
- A track slower than 5 km/h is **stationary**: it gets no path, and Near you says "Not moving".
- **Paths** start at the newest centroid and run 30 minutes along the velocity. The cone widens ±15° plus 2 km, with a mark at 15 minutes.
- With storm paths on, frames back 30 minutes (7 frames 5 minutes apart, `RainListing.pathFrames`) are fetched for the analysis set, whatever the time step. A played loop adds its own stops, so tracks can use up to an hour.
- Selection follows a cell by its track identity. A cell that isn't in the frame on screen shows no ring.
- *Alternative considered:* NWS storm-track products. Rejected, because none is free, keyless and in a map-tile format.

### Near you and the answer line
- **Here strength:** the strongest band within 1 km of the evaluation location.
- **Rows:** cells whose centroid is within the radius (16 km for local), nearest first, at most 3. Distance and direction run from the evaluation location to the centroid. Direction uses 8-point compass names. Speed rounds to 5 mph or 5 km/h.
- **The line:**
  - "<Strength> rain here." or "No rain here.", then the nearest cell, e.g. "Heavy 13 mi NW, moving east."
  - With no cell: the nearest pixel of any rain, e.g. "No rain here. Light rain 8 mi S."
  - With no rain at all: "No rain within 25 mi."
- **Place names** come from `MKReverseGeocodingRequest` on the cell's centroid (Apple Maps). They're cached by the coordinate rounded to 0.05° for the session, and dropped when the lookup fails. UI tests use a fixture namer.

### Loader, fallback, rest, budget and cache
- `RainLoader` does the work:
  - takes the services from `RainCoverage` for the evaluation location
  - asks each for its listing, skipping any that's resting
  - uses the first whose newest frame is 30 minutes old or less
  - otherwise keeps the freshest one it got, marked old
- **Failures:**
  - Failing means a non-2xx status, a timeout, `429`/`503`, or a listing that can't be parsed.
  - A timeout, a connection error or a `5xx` without `Retry-After` is asked once more before it counts (`RainLoader.fetch`). A `429` isn't retried.
  - A failed service rests 2 minutes (`restFor`). A `429` rests 15 minutes (`backOffFor`). `Retry-After` is honoured when it's longer.
  - A tile failure rests the service and clears the controller's last check, so its next step (5 seconds later) re-checks and the next service takes over. While every service fails, `RainController` checks every 2¼ minutes (`checkWhileFailing`, just past the rest) instead of every 5.
  - Why 2 minutes, not 15 (TestFlight, 11 Dec): one slow tile or listing used to rest a service for 15 minutes, so a short blip across the three services left Radar empty for a quarter of an hour. A listing every 2 minutes per service, only while Live radar is on screen, is still light on the free services, and the tile budget still caps tiles.
  - `URLError` offline codes (`notConnectedToInternet`, `networkConnectionLost`, `dataNotAllowed`, `internationalRoamingOff`) mean offline, not failure.
- **Rest:** in memory for the app's lifetime. Widgets never fetch rain, so nothing needs sharing.
- **Budget:** `RainTileBudget` copies `RequestBudget` (UserDefaults, local-day keys, limit 2,000). Each tile request reserves 1. The budget isn't in the app group, because only the app uses it.
- **Cache:**
  - `Caches/RainTiles/<service>/<frame epoch>/<z>-<x>-<y>.png` holds the raw response.
  - A tile is read from the cache before any request.
  - Everything older than 2 hours is purged whenever Radar starts showing rain.
- **Network** (`URLSessionRainFetcher`):
  - `URLSessionConfiguration.ephemeral`, with `httpCookieStorage = nil`, `httpShouldSetCookies = false`, `urlCache = nil` and a 10 s timeout.
  - User-Agent: `RideOrNah/<version> (+https://fit-it-foley.github.io/RideOrNah/)`.
  - Requests carry nothing else.

### Visibility and timing
- `RootView` tells `RainController` whether Radar is the selected tab. `scenePhase` tells it whether the app is active.
- Rain work runs only when Radar is visible and active, and either Live radar is shown or storm paths are on. It's a single task, cancelled on any change, which cancels the requests in flight.
- **Live radar Play:** loads the missing frames, then advances a stop every 0.4 s, holding two extra ticks on the newest.
- **Quick glance Play:** advances an hour every 0.65 s and wraps.
- Selecting, switching views or leaving stops playback.

### Preferences
- The default view and the time step are `Preferences.radar` (`RadarSettings`), set in Settings' Live radar section. They're saved with the rider's preferences but not in the shared iCloud record, so they stay on the device, as the view always has. A missing or unknown value decodes to its default.
- Radar opens on the default view each time the app starts. The view on screen isn't stored: the old `radar.view` key is removed at launch. Changing the default in Settings switches the Radar to it.
- Why Live radar by default (TestFlight, 16 Dec): riders open Radar to see the rain. Quick glance is one tap away, or the default for those who choose it.
- Each view's layers are stored in `UserDefaults` (`radar.layers.glance`, `radar.layers.live`), per device.
- Defaults:
  - Quick glance: storm paths off.
  - Live radar: storm paths on, ride areas off.

### Fixtures
- `RainFixture` builds listings and tiles for real request URLs. Tiles are synthetic storms drawn in IEM's palette, or GeoMet's or MRMS's for those services, and encoded with ImageIO.
- Storms are placed relative to the requested location, so the New York stub works. Each scenario sets service health:
  - `storm`: light rain here, and a heavy cell 13 mi NW moving east at 15 mph
  - `dry`
  - `lightOnly`
  - `old`: 45 minutes
  - `offline`
  - `unavailable`: coverage is empty
  - `iemDown`
  - `budgetSpent`
- The app selects one with `-rainSource fixture -rainScenario <name>`. Kit tests use the same fixtures through `RainLoader`.

### Platform updates
- `PrivacyInfo.xcprivacy` declares `NSPrivacyCollectedDataTypeCoarseLocation`: not linked, not tracking, purpose `NSPrivacyCollectedDataTypePurposeAppFunctionality`.
- The location purpose string no longer says Apple Weather only.
- `openspec/config.yaml` and `docs/privacy-policy.md` name the three hosts.
- `docs/manual-checks.md` updates the network and label checks.

### Request counts
- WeatherKit: none added.
- Rain tiles at the default 25 mi (40 km) radius: zoom 8 needs 4–9 tiles per frame.
  - Opening Live radar with storm paths on: 7 frames, about 30–60 tiles.
  - The newest frame only: 4–9 tiles.
  - A full loop: 5 frames every 15 minutes (about 20–45 tiles), 3 every 30 minutes, 2 every hour. It was 13 frames before the step setting. Replaying costs nothing.
  - Each 5-minute check while open: 1 listing plus one new frame (4–9 tiles).
- A rider who opens Live radar twice a day uses about 100–200 tiles, well inside 2,000.

## Risks / Trade-offs

- [IEM asks not to be used by apps with thousands of simultaneous users] → Fetch only while on screen, cache per frame, and cap each device at 2,000 a day. Tell IEM before scaling up, and revisit at about 625 subscribers.
- [Undocumented details such as `n0q_0.json` or GeoMet style names could change] → A parse failure counts as a service failure, so the next service takes over. Kit tests pin the parsers to captured responses.
- [MRMS colors are matched to the nearest IEM color, not decoded exactly] → It's the last fallback, the bands are wide, and a color-distance cap drops anything that isn't radar color.
- [GeoMet shows rain only, so Canadian snow isn't drawn] → This is stated in the key's note for Canada. Snow can follow by adding `RADAR_1KM_RSNO` at twice the requests.
- [Storm paths are estimates and could mislead] → They're labelled as estimates everywhere, drawn only for cells tracked across 3 or more frames over 10 minutes or more, never used in a verdict, and limited to 30 minutes.
- [Canvas redraws on every camera change] → It draws at most 16 images and a few paths per frame. Profile on an older device during the simulator check.
- [Moving the timeline into the map changes the shipped Quick glance] → The existing ride-radar UI tests keep their identifiers (`radar.hour`, `radar.area.*`, `radar.clear`, `radar.map`) and the hour strip's geometry.

## Migration Plan

- No data migration is needed. New preferences default as described, and the rain cache starts empty.
- The App Store privacy label (Coarse Location) and the hosted privacy policy change at the next App Store submission, with the owner's OK. TestFlight builds don't need them.
- Rollback: reverting the change removes the hosts and the view switch. Cached tiles in `Caches` are harmless and the system can purge them.

## Open Questions

- Whether to add GeoMet's snow layer for Canadian winters. This can follow without changing these specs, as another layer under "observed precipitation".
