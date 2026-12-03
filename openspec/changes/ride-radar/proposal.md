# Proposal

## Why

Riders asked for a radar screen. Their goal is to see, across today, which areas around them are worth riding. Today gives one call for the whole ride radius and lists the clear directions. A rider planning where to go wants to see where and when it's good. The verdict engine already checks every sample point hour by hour, so the app can draw this itself from the forecasts it already has, with no new weather source.

The 27 Nov TestFlight batch also asked for a radar. `group-ride-invites` declined it then, because live radar imagery would need a network destination other than Apple's. This change builds the radar on the device instead.

## What Changes

- Add a Radar tab alongside Today, Week and Alerts.
- Show a map of the evaluation location and ride radius, split into one area per sample point: 9 at the default 25 mi (40 km) radius, 17 at 50 mi (80 km) and above, and just the evaluation location for Local. Each area shows Ride, Maybe, Nah or Unknown for the selected hour.
- Add an hour-by-hour timeline from the current hour to the end of today, marking ride-window hours and darkness, and showing for each hour how many areas are Ride. Once today's riding is over, it shows tomorrow.
- Selecting an area lists its reasons for that hour. A line of text says which directions are clear at that hour.
- Build it all on the device from the forecasts Today already fetched. That means no new weather requests, no new network destinations, and no blending between sample points. An area shows only what its own sample point's forecast says.
- Add an hourly verdict for a single sample point to the verdict engine, so radar areas follow exactly the same rules as Today.
- The radar needs a subscription, like every other verdict.
- Live precipitation radar imagery (observed rain from weather radars) isn't part of this change. Neither WeatherKit nor MapKit offers it, so it needs third-party map services that vary by region. The rider wants it, with the source chosen automatically by where the rider is, so it gets its own change. That keeps this one buildable on Apple services alone.
- Non-goals: radar on widgets or the watch, days after tomorrow, route planning, and anything about layout, color or motion, which the design session owns.

## Capabilities

### New Capabilities
- `ride-radar`: the Radar tab, its areas, the hour timeline, area reasons, missing and stale data, refresh and attribution.

### Modified Capabilities
- `ride-verdict`: adds an hourly verdict at a single sample point, for any hour in the outlook, using the existing factor rules.
- `subscription`: the radar joins the list of features that need access.

## Impact

- Code: `VerdictEngine` in `RideOrNahKit` exposes the hourly per-point evaluation it already does internally. A radar model (areas, timeline, summaries) goes in `RideOrNahKit` so it can be tested with `swift test`. The app gains a fourth tab with a MapKit map.
- Privacy: no new permissions and no new hosts. The map is drawn by Apple Maps, which `rider-preferences` already allows, so Apple Maps sees which area the rider is viewing. The privacy policy currently only mentions place search under Apple Maps, so it gains a line about map display.
- WeatherKit requests: none added. The radar reuses the forecasts that Today and the background refresh fetch, under the same refresh intervals and daily budget.
- Depends on `rider-preferences` and `today-and-outlook` (profile, location, radius and shared forecasts). It works with or without `weather-provider-fallback`. If that ships, the radar shows the attribution of whichever service supplied the data.
- Decided in the design session (2026-12-02, boards in the "Radar — where and when to ride" row of the design canvas):
  - **Name and place.** The tab is called Radar and sits between Week and Alerts. The screen's headline says "Where to ride", so nobody expects live rain echoes.
  - **Area detail.** Nine areas at the default radius, built from the forecasts Today already has. A finer grid would add 8 requests per refresh (up to about +480 per rider per month, +60%), so it isn't used.
  - **Timeline.** Each hour shows how many areas are Ride, so the best time stands out without scrubbing.
  - **Live rain radar imagery.** Wanted, with the source chosen by the rider's region and silent fallback. It moves to its own change, because it adds non-Apple hosts and changes the privacy policy. That change is proposed once the regional sources are checked.
