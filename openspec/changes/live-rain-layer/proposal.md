# Proposal

## Why

Riders want to see where it's actually raining right now, not just what the forecast says. `ride-radar` built the Radar tab on Apple services alone and left live rain imagery to its own change, because neither WeatherKit nor MapKit offers it. Research on 2026-12-01 and 2026-12-02 found three free North American radar services that need no key and allow use in a paid app. On 2026-12-03 the rider chose free services only until about 625 subscribers, and asked for live rain in North America only. On 2026-12-05 the design session redrew the Radar tab around a choice of views, real radar colors, a key and smooth touches, and the rider settled the open questions.

## What Changes

- **Two Radar views.** The Radar tab gains a view switch:
  - **Quick glance** is the existing Ride, Maybe and Nah map. Its hour slider moves inside the map and gains a Play button that steps through the hours.
  - **Live radar** shows observed rain from weather radar over the same map.

  Radar opens on Live radar, or on the default view the rider picks in Settings (TestFlight feedback, 16 Dec; it first opened on Quick glance, then on the last view used). Velocity (Doppler wind) is wanted, but it moves to its own change once a free source is checked.
- **Map layers per view**, each view remembering its own: Ride areas (Live radar only: area outlines and verdict pills over the rain), Storm paths, and Roads.
- **The last hour of rain.** Live radar opens on the newest frame and states when it was observed. Its slider covers the last hour in stops 15 minutes apart, or 30 or 60 as the rider picks in Settings (TestFlight feedback, 16 Dec; it had 13 stops 5 minutes apart), and Play loops through them. Older frames load only when the rider plays or drags back, or when storm paths need them.
- **Storm paths, labelled as estimates.** The phone tracks storm cells (rain of at least moderate strength) across the frames. For each cell that has moved, it draws where the cell could be in the next 30 minutes, with a mark at 15 minutes. That is an estimate, the only one on the screen, and it's labelled as such. Observed rain and estimates never change a verdict.
- **Near you, in words.** An answer line and a "Near you" list say what's near: the rain at the rider's place, and up to three storm cells by strength, distance, direction, place name and movement. For example: "Light rain here. Heavy 13 mi NW, moving east."
- **Real radar colors and a key.** Every service is drawn on one 8-band scale (15 to 60+ dBZ), with Canada's rain rates converted onto it. A key explains each strength in rider terms, with rain rates in the rider's units, and explains storm paths.
- **Coverage:** the 50 US states, Puerto Rico, the US Virgin Islands and Canada, wherever one of the services has radar. The evaluation location picks the service. Elsewhere, Live radar says it isn't available there, and the ride areas still work.
- **Fixed order with silent fallback:**
  1. Iowa Environmental Mesonet NEXRAD mosaic (contiguous US).
  2. Environment and Climate Change Canada's MSC GeoMet (Canada and the contiguous US).
  3. NOAA's MRMS through the National Weather Service's map services, which also covers Alaska, Hawaii and the Caribbean.

  A service that errors, times out, rate-limits or offers nothing newer than 30 minutes is skipped. It rests for 15 minutes, and the first service takes back over once it recovers. Riders never see, pick or order a service.
- **Fetch only on screen:** tiles are requested only while Radar is on screen in the foreground, and only in Live radar or with storm paths on. Nothing is fetched in the background or for widgets, the watch or notifications. The app checks for a newer frame at most every 5 minutes.
- **Cache each frame for its lifetime.** Each tile is fetched once and reused until its frame is 2 hours old. Zooming in past the radar's own detail enlarges tiles already loaded.
- **Old frames:** older than 30 minutes, the screen says how old and that the rain may have moved. Older than 2 hours, the frame isn't shown.
- **Budget:** at most 2,000 rain tiles per device per day, separate from the 150-request forecast budget.
- **Credit** for the service in use, in text and without logos:
  - "Radar: NOAA NEXRAD via the Iowa Environmental Mesonet, Iowa State University"
  - "Contains information licenced under the Data Server End-use Licence of Environment and Climate Change Canada.", with a link to the licence
  - "Radar: NOAA National Weather Service (MRMS)"

  The licence uses the "Contains information licenced under…" statement when a dataset names no wording of its own, and GeoMet's radar pages name none (checked 2026-12-03).
- **Constraint change:** three non-Apple hosts, used only for Radar's rain and storm paths: `mesonet.agron.iastate.edu`, `geo.weather.gc.ca` and `mapservices.weather.noaa.gov`.
- **Revisit global or paid radar at about 625 subscribers.** Researched candidates:
  - Paid global tiles: Rainbow.ai (about $350/month) and Xweather ($0.0006 per tile).
  - Free European services, which need more work on the phone: DWD, MET Norway's yr-maps, Radar-DPC, EUMETNET OPERA and EUMETSAT's satellite estimate.

  Review the load on the free North American services then too (see Impact).
- **Non-goals:**
  - Velocity, which gets its own change.
  - Coverage outside North America, and Guam: MRMS covers it for free, but it's outside the rider's North America decision.
  - Snow from Environment Canada. GeoMet's rain layer shows rain only. Iowa and NOAA show snow as reflectivity.
  - Paid services, and forecast or extrapolated rain imagery.
  - Using observed rain or storm paths in any verdict.
  - Rain on widgets, the watch or notifications.

## Capabilities

### New Capabilities
- `live-rain`: Radar's two views and their layers, plus Live radar itself. That covers coverage, service order and fallback, the past-hour frames and their freshness, one color scale with its key, Near you, storm paths as estimates, when tiles are fetched, frame caching, the daily tile budget, credits, and VoiceOver. It also holds the rule that neither rain nor estimates change a verdict.

### Modified Capabilities
- `app-platform`: the three radar hosts join the allowed network destinations, and what they may receive is limited. The privacy label lists Coarse Location, and the privacy manifest declares it.
- `ride-radar`: Quick glance's hour timeline gains Play.

## Impact

- **Code:**
  - A new `LiveRain` module in `RideOrNahKit`, testable with `swift test`. It covers:
    - coverage and service order, failure and rest
    - frame times and age, tile maths, the tile cache and the daily budget
    - decoding each service's colors into the shared scale
    - storm-cell detection and tracking, Near you, and the answer line
  - The app gains a rain controller, the view switch, rain and storm paths drawn over the existing Radar map, the in-map time panel with Play, key and Near you cards, and the credit. It uses `URLSession` with no cookies and no new packages. No keys are needed.
  - Debug fixtures stand in for the services, so every path is tested without a network.
- **Privacy:**
  - No new permissions.
  - Each tile request reveals the phone's IP address and the map area viewed (the tile's position, tens of miles or kilometres across), plus the frame time and a User-Agent naming the app and its support contact. No cookies, identifiers, settings or rider coordinates are sent.
  - The Iowa Environmental Mesonet says it collects no personal information. The National Weather Service's privacy notice says it logs IP addresses and requested URLs. No privacy notice was found for GeoMet.
  - The map area viewed is coarse location. As the rider decided on 2026-12-03, the App Store label lists Coarse Location, not linked and not used for tracking, for app functionality. The privacy manifest declares the same.
  - `weather-provider-fallback`, which would make the same label change for the National Weather Service, isn't on main. This change carries the label change itself.
  - Place names in Near you come from Apple Maps reverse geocoding of the storm's position, an existing allowed destination.
  - `docs/privacy-policy.md` names the three hosts and what they receive. The hosted page and the App Store label change at release.
- **WeatherKit requests:** none added. Neither view makes forecast requests beyond what Today and `ride-radar` already make.
- **Other requests:**
  - Rain tiles only, about 4–9 per frame for the default 25 mi (40 km) radius. That's roughly 50–120 KB per frame.
  - Opening Live radar with storm paths on loads the last 30 minutes (7 frames, about 30–60 tiles). A full loop is 13 frames (about 50–120 tiles).
  - Each device is capped at 2,000 tiles a day. None count toward the forecast budget.
- **Cost:** $0. All three services are free, keyless and allow commercial use.
- **Load on free services:**
  - The Iowa Environmental Mesonet asks: "Please do not use these services in applications that have thousands of simultaneous users!" At today's scale, only a handful of riders will have Radar open with rain at once. Only on-screen use fetches, and caching keeps it lower.
  - That limit is one reason to revisit at about 625 subscribers, and to tell the Mesonet about the app before then.
  - Environment Canada and NOAA publish no limits.
- **Constraint and policy updates:** `openspec/config.yaml`'s network-destination and privacy constraints name these hosts for Radar's rain only. `docs/privacy-policy.md` changes with them. The App Store label and the hosted policy change at release, with the owner's OK.
- **Dependencies and archive order:**
  - The `app-platform` delta rewrites the requirement that `rider-preferences` last changed, so archive `rider-preferences` first.
  - The `ride-radar` delta adds to `ride-radar`'s spec, so archive `ride-radar` first.
  - If `weather-provider-fallback` ships later, its `app-platform` delta must keep these hosts and this label wording.
- **Decided by the rider:**
  - 2026-12-03: free services only until about 625 subscribers, and live rain in North America only. The source falls back silently and riders never pick one. The order is the Iowa Environmental Mesonet, Environment Canada GeoMet, then NOAA MRMS. The label lists Coarse Location.
  - 2026-12-05/06, from the design board:
    - The past-hour loop, loaded on demand, with the cap raised to 2,000 tiles.
    - Storm paths and movement, labelled as estimates.
    - Velocity researched now, as its own change.
    - The Quick glance changes folded into this change.
- **Chosen in this proposal:**
  - Radar opens on Quick glance the first time, which covers "off until turned on". Changed after TestFlight feedback on 16 Dec: Radar opens on Live radar unless the rider picks Quick glance as the default in Settings.
  - Frames older than 2 hours are hidden.
  - A failed service rests for 15 minutes.
  - Storm paths need a cell tracked across at least 3 frames over at least 10 minutes.
  - Canada shows rain only.
