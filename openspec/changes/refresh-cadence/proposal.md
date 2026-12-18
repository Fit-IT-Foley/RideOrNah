# Proposal

## Why

TestFlight feedback, 2026-12-16: the forecast on screen goes stale while the app stays open, and the morning notification is built from a refresh that runs about 90 minutes before it. The owner decided: "every 30 min while open, and once when opening again after a while or for the first time, and only once 15 min before the daily notification is sent out".

Today the app refreshes only when it launches, returns to the foreground, or the profile changes, and reuses a foreground forecast for 60 minutes. Nothing refreshes while the app just stays open. The background refresh before the notification is asked for 90 minutes ahead.

## What Changes

- **On screen:** while the app is in the foreground, it refreshes under the foreground rule every 30 minutes, timed from the last fetch. A refresh that brings nothing new (offline, WeatherKit resting, budget spent) waits another 30 minutes, so a failing service is asked at most twice an hour. It stops while the app is in the background or the device is locked, and fetches nothing without a subscription.
- **Launch and return:** the foreground reuse interval drops from 60 to 30 minutes, so the app fetches on launch and on return when the forecast is 30 minutes old or more, the same "stale" as the on-screen timer. A launch with a younger cached forecast (from a widget or the background refresh) reuses it.
- **Before the notification:** the background refresh is asked for 15 minutes before the notification instead of about 90, and at most once per notification.
- Not changed: the manual (15 minutes), background and widget (2 hours) intervals, the 150-a-day budget, WeatherKit's rest after failures, and notification content.

## Capabilities

### New Capabilities
- None.

### Modified Capabilities
- `weather-data`: the foreground reuse interval is 30 minutes, and a new requirement sets the on-screen refresh cadence.
- `ride-notifications`: the background refresh before delivery starts about 15 minutes ahead, at most once per notification.

## Impact

- Code: `RefreshPurpose.foreground.reuseInterval` and a new `ForegroundCadence` in WeatherData. `ForecastController` gains `lastAttempt` and `keepFresh(sleep:)`. `RootView` runs `keepFresh` in a task tied to the active scene phase. `BackgroundRefresh.lead` becomes 15 minutes, with `nextBegin(fireDates:now:)`, and `NotificationCoordinator` records `backgroundRefreshBegins`.
- Privacy: none. No new permissions, and nothing new leaves the device.
- WeatherKit requests: one request per sample point per refresh. `SampleLayout` gives 1 point for a local radius, 9 for a radius under 80 km (10 and 25 mi presets), and 17 at 80 km (50 mi) or more.

  | Radius | Points | Refreshes per hour on screen, before → after | Requests per hour on screen, before → after | Hours on screen to spend the 150 budget, after |
  |---|---|---|---|---|
  | Local | 1 | 0 (at most 1, only on return after 60 min) → 2 | ≤1 → 2 | about 75, never in a day |
  | 10–25 mi (16–40 km) | 9 | 0 (at most 1) → 2 | ≤9 → 18 | about 8.3 |
  | 50–100 mi (80–160 km) | 17 | 0 (at most 1) → 2 | ≤17 → 34 | about 4.4 |

  - The daily budget stays 150 per device, so the worst case stays about 4,500 requests per rider per month. A rider who keeps the app on screen all day at a large radius now reaches the budget and sees "refreshing paused until tomorrow", as the budget requirement already describes.
  - Monthly estimate: the `weather-provider` design assumed about 3 refreshes a day (~90 / ~800 / ~1,500 requests per rider per month for local / default / large radius). The shorter foreground interval and the on-screen timer add about one refresh a day for a typical rider (returns 30–60 minutes apart now fetch, and sessions longer than 30 minutes refresh once). At about 4 a day: ~120 / ~1,100 / ~2,000 requests per rider per month, about +35%. Apple's free 500,000 monthly calls then cover about 460 active riders at the default radius, down from about 600. Past that, at about $50 per million calls, a rider costs about $0.05 a month instead of $0.04.
  - Background refresh: still at most one per notification, and it fetches only when the cache is 2 hours old or more, so 0, 1, 9 or 17 requests as before. No change to the count.
