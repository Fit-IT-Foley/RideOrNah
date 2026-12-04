# Proposal

## Why

On 2026-12-04 Apple refused every WeatherKit request from the TestFlight build: the app IDs had WeatherKit under Capabilities but not under App Services. The app, its widgets and background refreshes kept retrying, each refresh sent all 9 requests, and every failed request counted toward the 150-request daily budget. By the time the switch was fixed, the owner's phone had used up the budget. It showed "Refreshing is paused until tomorrow", with "Forecast missing" for every day, until midnight. Any future WeatherKit outage or refusal would do the same to every rider, so the app should back off from a failing service instead of spending its budget on it.

## What Changes

- **A refresh stops at the first failure.** When a WeatherKit request fails because the service is unavailable, rate-limited or refusing authorization, or because the device is offline, and nothing in that refresh has succeeded yet, the refresh starts no more requests. The requests already under way, up to 4, finish. Requests a refresh never sends don't count toward the daily budget.
- **A failing service rests.** When a refresh delivers no sample point because WeatherKit is unavailable, rate-limited or refusing, WeatherKit rests. The app and its extensions send it nothing until the retry time it gives, or else for 15 minutes. Each failed attempt in a row doubles the rest, up to 2 hours. Rest state is shared by the app and its widgets. Going offline stops the refresh but never starts a rest.
- **After a rest, one request goes first.** The first refresh after a rest ends sends a single request, for the evaluation location, before any other. When it succeeds, the rest and the doubling end and the other points are requested in the same refresh. When it fails, the next rest begins.
- **"Try again" still works during a rest.** A refresh the rider explicitly asks for sends that single first request even while WeatherKit rests, so the button never does nothing.
- **Riders see nothing new.** During a rest, refreshes use cached forecasts with their age and report the failure that started the rest, so the existing messages ("Apple Weather isn't responding", "Weather isn't available in this version") still apply.
- **A one-day outage costs at most about 20 requests.** That's 4 at the first failure, then one per rest. Without this change, it could use the whole budget of 150.
- **Setup documentation.** `docs/app-store-connect.md` gains the step that was missed: tick WeatherKit under App Services for the app and widget IDs, with the symptoms of a missing tick and how to check it on a simulator.
- **Finishing `weather-provider`.** WeatherKit now works with a signed build, so `weather-provider`'s three open live checks (tasks 3.2, 3.3 and 5.1) can be run and ticked. That lets `weather-provider` be archived before this change.
- **Aligning `weather-provider-fallback`.** It is still a draft, so its "Resting a failing service" requirement becomes a modification of this one. It keeps the same rest rules and adds moving on to the National Weather Service during a rest.
- **Defaults chosen here, open to change:** a 15-minute first rest, doubling up to 2 hours, for every kind of failure, and the single first request after a rest. The draft fallback plan used 1 hour for refusals, but starting short brings riders back sooner after a brief problem, and the doubling keeps a long outage cheap.
- **Non-goals:** a different message for riders during a rest, changing how WeatherKit errors are classified, and any fallback service.

## Capabilities

### New Capabilities
- None.

### Modified Capabilities
- `weather-data`: adds "Resting a failing service", which covers stopping a refresh early, rests shared across the app and extensions, the first request after a rest, and "Try again" during a rest. `weather-data` is defined by the `weather-provider` change, which isn't archived yet.

## Impact

- **Code:** `WeatherData` in `RideOrNahKit` gains `ServiceRest`, which keeps rest state in app-group defaults the way `RequestBudget` does. `ForecastStore` reserves budget per request instead of all at once, stops starting requests at the first failure, and consults `ServiceRest`. The app's `ForecastController`, its background evaluation, the widget timeline provider and the debug pipeline screen pass the shared rest state. No new packages.
- **WeatherKit requests:** none added in normal use. During an outage, far fewer: at most about 20 a day instead of up to 150. After a rest, the first request goes out alone before the rest, which adds one round trip of waiting but no requests.
- **Privacy:** none. No new permissions, and no new data leaves the device.
- **Cost:** none.
- **Riders:** nothing new on screen. After an outage, the forecast comes back within 2 hours on its own, or right away when the rider taps "Try again", and the day's budget is still there.
- **Dependencies:** archive after `weather-provider`. Until then, `weather-data` isn't in `openspec/specs/`, and archiving this change first would create that spec with only this requirement.
