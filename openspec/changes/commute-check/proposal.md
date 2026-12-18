# Proposal

## Why

TestFlight feedback (9 Dec 2026) asked the app to "see where I live and where I work and then tell me whether or not I can ride to work and ride home", including what time the rider goes to work, gets off, and which days they work. Today the app judges one evaluation location and its ride radius. A commuter whose work is 30 mi (48 km) away gets a call for home only, and the hours that matter are the two rides, not the whole day.

## What Changes

- Riders can set up a commute: Home and Work (from their saved places), the days they work, the time they leave for work, the time they leave work, and how long the ride takes. It's off until the rider sets it up.
- The app judges the commute along a straight line from Home to Work: Home, Work and points in between, no more than 10 mi (16 km) apart, at most 8 points in all.
- For every workday in the outlook, the app gives two calls: **To work** and **Home**. Each covers the ride's own time at every point on the line, with the same limits and factor rules as the rest of the app. The worst point and hour drive each call, and each lists its reasons with where and when.
- Today and the outlook show the commute calls on workdays. Days off show none.
- Non-goals: turn-by-turn routes or road directions, more than one commute, judging the time at work, and reading the rider's calendar to find workdays.

The same feedback batch asked for calendar entries that say where the rider is riding and when, with suggestions per area. Reading the rider's calendar would change the app's "we never read your calendar" promise, so that part waits for the owner's decision and isn't in this change.

## Capabilities

### New Capabilities
- `commute-check`: setting up a commute, sampling weather along it, and judging the ride to work and the ride home on each workday.

### Modified Capabilities
- None. The commute uses `ride-verdict`'s hourly point verdicts, `weather-data`'s sampling and budget, and `rider-preferences`' saved places without changing their requirements.

## Impact

- App: a commute setup screen in settings, commute calls on Today and the outlook. Logic for the route points and the two calls goes in RideOrNahKit.
- Privacy: no new permissions. Home and Work are already saved places. The rounded coordinates of the route points go to WeatherKit, like every other sample point. The commute syncs through the rider's own iCloud when sync is on. Nothing is sent to us.
- WeatherKit requests: up to 8 more forecasts per refresh, fewer when a route point rounds to a sample point already fetched. They follow the existing refresh intervals and count toward the same 150-a-day budget. A rider who refreshes in the foreground once an hour for 16 hours adds at most 128 requests a day, so the design must decide whether commute points refresh only around the commute hours.
- Straight-line points, not a road route: Apple Maps directions isn't one of the allowed uses of Apple Maps in `openspec/config.yaml`, and a straight line is close enough for weather at 10 mi (16 km) spacing.
- Open questions for the design session and the owner:
  - Where the commute calls sit on Today and in the outlook, and whether they replace the ride-window call on workdays.
  - Whether the morning notification leads with the commute on workdays (after `notification-verdict-title` lands).
  - Whether setting up a commute should also create matching ride windows.
