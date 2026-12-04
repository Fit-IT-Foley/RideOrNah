# Design

## Context

`ForecastStore.snapshot` builds the list of stale sample points (center first), reserves budget for all of them in one `RequestBudget.reserve` call, then fetches them with up to 4 requests in flight. A failure only affects its own point, so during an outage every refresh sends and pays for all 9 (or 17) requests. Three callers build a store against live WeatherKit: `ForecastController` (foreground, manual and background refreshes), `WidgetLoader` in `Presentation` (widget timelines), and the DEBUG `WeatherDebugView`. Each one passes `RequestBudget(suiteName: group)`, so the budget is shared through app-group defaults. `WeatherKitProvider` maps WeatherKit's errors to `WeatherSourceError` (`offline`, `serviceUnavailable`, `notAuthorized`). The refusal seen on 2026-12-04, `WDSJWTAuthenticatorServiceListener.Errors` code 2, maps to `serviceUnavailable`. See proposal.md for why.

## Goals / Non-Goals

**Goals:**
- Keep a whole day of WeatherKit failures under about 20 requests per device, without the rider doing anything.
- Share rest state between the app and its widgets, so no process keeps retrying while another has backed off.
- Leave normal refreshes exactly as fast and as cheap as today.

**Non-Goals:**
- Reclassifying WeatherKit errors, or adding a rate-limited case. `weather-provider-fallback` adds `rateLimited(retryAfter:)` for its HTTP service.
- Retrying a failed point within the same refresh.
- Any change to what riders see.

## Decisions

### `ServiceRest` in app-group defaults

A new `ServiceRest` struct in `WeatherData`, built like `RequestBudget`: `init(suiteName:)`, with state in the suite's defaults under `weather.rest.until` (Date), `weather.rest.reason` (the `WeatherSourceError` raw value), and `weather.rest.streak` (Int).

- `status(now:)` returns `.ready`, `.resting(until:reason:)`, or `.probeFirst(reason:)`. `.probeFirst` means the rest has ended but no request has succeeded since.
- `recordFailure(_:now:retryAfter:)` sets `streak += 1` and `until = max(retryAfter, now + min(15 min × 2^(streak − 1), 2 h))`.
- `recordSuccess()` clears all three keys.
- An `until` more than 24 hours ahead is treated as expired, so a clock change can't strand the app in a rest.

Alternatives considered: in-memory state per process, rejected because the widget extension and the app are separate processes and the spec requires a shared rest. A file in the forecast cache folder, rejected as more code than defaults for three values, and the cache can be purged.

### Reserve budget per request, not per refresh

The store reserves 1 from the budget just before starting each request, instead of reserving all stale points up front. A refresh that stops early never pays for its unsent requests. When a reservation returns 0, the store stops starting requests, and the outcome is `budgetLimited` as today.

Alternative: reserve up front and refund the unsent requests. Rejected, because a refund can race with another process that has already read the count.

### Stop starting requests at the first failure before any success

The fetch loop keeps a `delivered` flag. When a result is a failure and `delivered` is false, it sets `stopped` and starts nothing more. The up to 3 other requests in flight still finish. A failure after a success is an ordinary point failure, and fetching continues. Points never requested are reported as failed, so the existing outcome rules give `partial` when something arrived. When nothing arrived, they give `offline`, `notAuthorized` or `serviceUnavailable`, using the existing precedence.

Alternative: stop at any failure. Rejected, because a single bad point after others have arrived shows the service is up, and stopping would leave riders with less of the map for no gain.

### When a rest starts and ends

After the fetch, if no point was delivered and every failure was `serviceUnavailable` or `notAuthorized`, the store calls `recordFailure` with that outcome's error. Offline failures never touch `ServiceRest`. Any delivered point calls `recordSuccess`.

Before fetching, the store checks `status(now:)`:

- `.ready`: fetch as today, with the early stop.
- `.resting` and the purpose isn't `.manual`: send nothing, use cached entries, and set the outcome from the stored reason.
- `.resting` with `.manual`, or `.probeFirst`: fetch the first stale point on its own (the center when stale, because points are ordered center first). On success, call `recordSuccess` and fetch the remaining stale points in parallel. On a service failure, call `recordFailure` and stop. On an offline failure, stop without changing the rest.

The store skips `ServiceRest` when the provider makes no network requests, the same rule the budget uses, so fixtures and previews are unaffected. Its `rest` parameter is optional and defaults to nil, so existing tests keep their behavior.

### Durations

The first rest is 15 minutes for every kind of failure, doubling each time in a row up to 2 hours. A retry time from the service wins when it is later. WeatherKit's framework doesn't expose one, so `WeatherKitProvider` passes none.

**Request count for a day of refusals, with the app refreshing every 5 minutes:** 4 for the first refresh (the requests in flight), then one single request at each rest's end. Rests end at 00:15, 00:45, 01:45 and 03:45, then every 2 hours through 23:45: 14 single requests. That's **18 requests** in total, against up to 150 today.

In normal use, no requests are added. After a rest, the first request goes out alone, which adds one round trip of waiting, about 0.3–1 s, to that one refresh.

Alternative: 1 hour for refusals, as the fallback draft had. Rejected for now. The refusal seen on 2026-12-04 arrives as `serviceUnavailable` anyway, and a short first rest brings riders back sooner after a brief problem while the doubling keeps a long outage cheap.

### Wiring

`ForecastController.live` creates one `ServiceRest(suiteName: group)` next to its `RequestBudget` and passes it to every store it builds when live, including `backgroundEvaluation`. `WidgetLoader` gains a `rest` property, which `RideOrNahWidgets.loader()` fills from the same suite. The DEBUG pipeline screen's live source passes it too, so the screen shows what riders would get.

### Setup documentation

Step 1 of "One-time setup" in `docs/app-store-connect.md` gets a sub-step:

- In Certificates, Identifiers & Profiles, tick WeatherKit on the App Services tab for `com.rideornah.RideOrNah` and `com.rideornah.RideOrNah.Widgets`. The watch targets don't call WeatherKit.
- Neither Xcode nor `asc` sets this switch.
- The symptom is "Apple Weather isn't responding" on every screen. The device log shows HTTP 401 from `weatherkit.apple.com/v3/token`, followed by `WDSJWTAuthenticatorServiceListener.Errors` code 2.
- To check: launch a DEBUG build on a simulator with `-openWeatherDebug YES -weatherSource live -skipFirstRun YES -accessStub active`, and look for "Outcome: complete".

## Risks / Trade-offs

- **[Two processes probe at once]** The app and a widget can both see a rest end and each send a single request. → Each probe is one request and the budget still caps the day. The 18-request figure assumes one process, so the spec's limit of 20 leaves a little room.
- **[A transient failure starts a rest]** If the first requests of a refresh all fail briefly while WeatherKit is actually fine, riders see "Apple Weather isn't responding" for up to 15 minutes. → "Try again" sends a probe at once, and the next automatic refresh after 15 minutes probes too.
- **[A refusal looks like an outage]** A setup problem such as the missing App Services switch keeps arriving as `serviceUnavailable`, so riders are told to try again later rather than to update. → The new setup documentation covers it. Reclassifying the error is a separate decision about what riders see.
- **[An early stop leaves gaps]** Points never requested show as missing until the next refresh. → That refresh refetches them, because they aren't cached.

## Migration Plan

Nothing to migrate. The three new defaults keys start empty, which means `.ready`. Rolling back leaves harmless unused keys.
