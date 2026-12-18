# Design

## Context

`ForecastStore` reuses a cached point when it's younger than `RefreshPurpose.reuseInterval` (foreground 60 min, background and widget 2 h, manual 15 min), keeps to `RequestBudget` (150 a day) and skips requests while `ServiceRest` rests WeatherKit. `RootView` refreshes on launch (`.task(id: activeProfileID)`) and on every return to `.active`. `NotificationCoordinator.rebuild` submits a `BGAppRefreshTaskRequest` 90 minutes before the first planned notification.

## Decisions

- **One definition of stale.** The foreground reuse interval becomes 30 minutes, and the on-screen timer uses the same interval (`ForegroundCadence.interval` reads it). A timed refresh therefore always finds the cache stale, and a return within 30 minutes of a fetch never fetches.
- **When the next on-screen refresh is due.** `ForegroundCadence.nextRefresh(fetchedAt:lastAttempt:now:)` in WeatherData, pure and tested with `swift test`:
  - 30 minutes after the forecast in hand was fetched, while the last attempt came before that;
  - otherwise 30 minutes after the last attempt, so a refresh that brought nothing (offline, resting, budget spent, partial with an old point) isn't retried for another interval. That's what keeps the timer from hammering a failing service: the store's rest and budget already make those refreshes send nothing, and the cadence keeps them twice an hour at most.
  - With nothing fetched and nothing tried yet, one interval from now, because the launch refresh in `RootView` runs on its own. This avoids two concurrent refreshes at launch fetching the same points.
- **The loop.** `ForecastController.keepFresh(sleep:)` loops while its task isn't cancelled: work out when the next refresh is due, sleep until then, refresh under `.foreground`. It works it out again after every sleep, so a pull to refresh or profile change during the sleep moves the next refresh. `refresh(_:)` records `lastAttempt` at its start, before the lock and place checks, so a locked or placeless refresh still counts as an attempt and the loop can't spin. The sleep is injected, so tests move a `MovableClock` instead of waiting.
- **Only in the foreground.** `RootView` runs `keepFresh` in `.task(id: scenePhase == .active)`. Leaving `.active` (background, lock, app switcher) cancels the task, and coming back starts it again, which refreshes at once when the forecast went stale while away. The access check in `onChange(of: scenePhase)` still runs first and is followed by a foreground refresh, as before. That refresh matters at launch: if the launch refresh ran while the subscription was still unknown, it fetched nothing, and without the follow-up the cadence would wait 30 minutes with no forecast. When the forecast is under 30 minutes old the follow-up reuses the cache and sends no request.
- **No access.** `refresh(_:)` already returns without fetching when locked, so the timer fetches nothing for a rider without a subscription.
- **Background refresh 15 minutes ahead, once per notification.** `BackgroundRefresh.lead` is 15 minutes. `BackgroundRefresh.nextBegin(fireDates:now:)` picks the first notification whose refresh start (fire time minus 15 minutes) is still in the future. After the refresh for 06:30 runs at 06:15 or later, the rebuild asks for tomorrow's 06:15, not 06:30's again, and a foreground rebuild between 06:15 and 06:30 does the same. `NotificationCoordinator.backgroundRefreshBegins` records the start asked for, so tests can check it without `BGTaskScheduler`.

## Risks / Trade-offs

- [iOS starts a background refresh at or after its earliest begin date, often later] → With 15 minutes of lead, it more often runs after the notification is delivered. The notification is always scheduled ahead from the newest forecast, so delivery doesn't depend on it, and "Honest forecast age" still covers an older forecast. The owner chose the shorter lead for a fresher forecast when iOS does run it in time.
- [More WeatherKit requests] → About +35% per rider per month at the default radius (see the proposal), bounded by the unchanged 150-a-day budget.
- [A long on-screen session at 50–100 mi spends the budget in about 4.4 hours] → The budget requirement already shows cached forecasts and "paused until tomorrow". Accepted by the owner's cadence choice.
