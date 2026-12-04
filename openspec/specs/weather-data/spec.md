# weather-data Specification

## Purpose
Defines how RideOrNah samples, fetches, caches and budgets weather forecasts across a rider's ride radius, how it attributes the data, and how it reports failures, so verdicts stay accurate and running costs stay predictable.

## Requirements

### Requirement: Sample point layout
The system SHALL choose sample points from the evaluation location and ride radius. A local radius SHALL use only the evaluation location. A radius under 80 km (49.7 mi) SHALL use the evaluation location plus one point in each of the eight compass directions (N, NE, E, SE, S, SW, W, NW) at the full radius. A radius of 80 km (49.7 mi) or more SHALL also add eight points at half the radius. The 50 mi (80 km) radius preset is stored as exactly 80 km, so it gets the inner ring.

#### Scenario: Default radius
- **WHEN** the ride radius is 25 mi (40 km)
- **THEN** nine sample points are used: the evaluation location and eight points 25 mi (40 km) away in each compass direction

#### Scenario: Large radius
- **WHEN** the ride radius is 100 mi (160 km)
- **THEN** seventeen sample points are used: the evaluation location, eight at 50 mi (80 km), and eight at 100 mi (160 km)

#### Scenario: Local radius
- **WHEN** the ride radius is local
- **THEN** only the evaluation location is sampled

### Requirement: Coordinate precision
The system SHALL round every sample coordinate to 0.01° of latitude and longitude before sending it to the weather service or using it as a cache key.

#### Scenario: Rounded request
- **WHEN** the evaluation location is 40.712776, -74.005974
- **THEN** the center sample is requested as 40.71, -74.01

### Requirement: Forecast coverage
For each sample point, the system SHALL obtain: hourly conditions from 12 hours before the start of today through the end of the sixth day after today; sunrise and sunset for today and the next six days; and official weather alerts where the weather service offers them. Each hour SHALL include, where available, air temperature, feels-like temperature, relative humidity, sustained wind, gusts, UV index, visibility, precipitation chance, precipitation amount, and condition hazards (thunderstorm, hail, frozen precipitation, fog).

#### Scenario: Lookback for wet roads
- **WHEN** forecasts are fetched at 06:00
- **THEN** hourly data starts at 12:00 the previous day, so rain before the first ride window is known

#### Scenario: Alerts unsupported in the region
- **WHEN** the weather service offers no alerts for a sample point's region
- **THEN** that sample is marked "alerts unavailable", so the verdict can report alerts as not checked

### Requirement: Forecast reuse and refresh intervals
The system SHALL reuse a cached forecast for a sample point instead of requesting a new one when the cached forecast is younger than the refresh interval for the purpose of the request: 60 minutes while the app is in the foreground, 2 hours for background refreshes and widgets, and 15 minutes for a refresh the rider explicitly requests.

#### Scenario: Reopening the app
- **WHEN** the rider opens the app 40 minutes after the last fetch
- **THEN** cached forecasts are used and no weather request is made

#### Scenario: Pull to refresh too soon
- **WHEN** the rider requests a refresh 10 minutes after the last fetch
- **THEN** no request is made, and the result reports the forecast as already current

#### Scenario: Widget refresh
- **WHEN** a widget needs data 90 minutes after the last fetch
- **THEN** cached forecasts are used and no weather request is made

### Requirement: Daily request budget
The system SHALL make at most 150 weather requests per device per local calendar day, counted across the app and all its extensions. When the budget is exhausted, it SHALL serve cached forecasts and report that refreshing is paused until tomorrow.

#### Scenario: Budget exhausted
- **WHEN** 150 requests have been made today and the cached forecast is 3 hours old
- **THEN** no request is made, the cached forecast is used, and the result is flagged budget-limited

#### Scenario: New day
- **WHEN** the local date changes
- **THEN** the budget resets to 150

### Requirement: Shared on-device cache
Forecasts fetched by the app or any of its iPhone extensions SHALL be reusable by all of them without another request.

#### Scenario: Widget after app refresh
- **WHEN** the app fetched forecasts 5 minutes ago and a widget then needs data for the same sample points
- **THEN** the widget uses those forecasts and makes no request

### Requirement: Data retention
The system SHALL delete cached forecasts more than 48 hours old. Cached forecasts SHALL be stored only on the device, in storage excluded from backups.

#### Scenario: Old cache entries
- **WHEN** a cached forecast was fetched 49 hours ago
- **THEN** it is deleted the next time the cache is accessed

### Requirement: Failure reporting
The system SHALL report the outcome of every forecast request set as one of: complete; partial (naming the sample points that failed); offline; weather service unavailable; not authorized to use the weather service; or budget-limited. In every non-complete case, it SHALL return the freshest cached forecasts available, with their age, or no forecast at all, and SHALL NEVER substitute invented or default weather values.

#### Scenario: Offline with cache
- **WHEN** the device is offline and a 4-hour-old forecast is cached
- **THEN** the cached forecast is returned with its age, and the outcome is offline

#### Scenario: Offline without cache
- **WHEN** the device is offline and nothing is cached
- **THEN** no forecast is returned, the outcome is offline, and the resulting verdict is Unknown

#### Scenario: Some ring points fail
- **WHEN** the requests for the SW and W points fail and the rest succeed
- **THEN** the outcome is partial, naming SW and W, and the successful samples are returned

### Requirement: Weather attribution
Every app screen that presents weather-derived information, including verdicts, SHALL show the Apple Weather mark matching the current light or dark appearance, and a link to Apple's weather data attribution page. The `widgets` and `watch-app` capabilities define attribution for their own surfaces.

#### Scenario: Verdict screen
- **WHEN** a screen shows a verdict or any forecast value
- **THEN** the Apple Weather mark and a working attribution link are visible on that screen

### Requirement: Development weather source
Debug builds SHALL offer a fixture weather source with named scenarios (at least: clear day, afternoon rain, storm to the north, freezing morning, gusty) that makes no network requests. Release builds SHALL always use the live weather service.

#### Scenario: Debug fixture
- **WHEN** a debug build is launched with the fixture source and the "storm to the north" scenario selected
- **THEN** forecasts come from the fixture, no network request is made, and the north sample points show thunderstorms

#### Scenario: Release build
- **WHEN** a Release build is launched with the fixture launch arguments
- **THEN** the arguments are ignored, no fixture data is shown, and the debug weather screen doesn't exist

### Requirement: Resting a failing service
When a weather request fails because the weather service is unavailable, rate-limited or refusing authorization, or because the device is offline, and no request in that refresh has succeeded yet, the system SHALL start no further requests in that refresh. Requests already under way SHALL be allowed to finish. Sample points the refresh never requested SHALL be reported as failed, and requests never sent SHALL NOT count toward the daily budget.

When a refresh delivers no sample point because the service is unavailable, rate-limited or refusing authorization, the system SHALL rest that service. While a service rests, neither the app nor any of its extensions SHALL send it requests. A rest SHALL last until the retry time the service gives, when it gives one. Otherwise it SHALL last 15 minutes, doubling with each further such refresh in a row, up to 2 hours. Being offline SHALL NOT start a rest.

While the service rests, a refresh SHALL use cached forecasts with their age, or return no forecast when none is cached, and SHALL report the outcome of the failure that started the rest. The first refresh after a rest ends, and any refresh the rider explicitly requests during a rest, SHALL send a single request before any other, for the evaluation location whenever that point needs one. When that request succeeds, the rest and its doubling SHALL end, and the other sample points SHALL be requested in the same refresh. When it fails because the service is unavailable, rate-limited or refusing, the next rest SHALL begin.

#### Scenario: Refresh stops at the first refusal
- **WHEN** WeatherKit refuses authorization for the first request to finish in a 9-point refresh, and none of that refresh's requests has succeeded
- **THEN** no further requests start, at most 4 requests are sent in that refresh, only those count toward today's budget, the outcome is not authorized, and WeatherKit rests for 15 minutes

#### Scenario: One failed point after others arrive
- **WHEN** 3 points of a 9-point refresh have been delivered and the SW request then fails because WeatherKit is unavailable
- **THEN** the other requests still go out, the outcome is partial, naming SW, and no rest starts

#### Scenario: Widget during a rest
- **WHEN** WeatherKit was unavailable for a refresh at 09:00, and a widget refreshes at 09:10 with a 3-hour-old forecast cached
- **THEN** no request is made, the cached forecast is used with its age, and the outcome is weather service unavailable

#### Scenario: Rest grows while failures continue
- **WHEN** WeatherKit was unavailable at 09:00 and rested until 09:15, and the first refresh after that, at 09:20, finds it still unavailable
- **THEN** that refresh sends exactly one request, and WeatherKit rests until 09:50

#### Scenario: Try again during a rest
- **WHEN** the rider asks for a refresh at 09:05 while WeatherKit rests until 09:15, and WeatherKit has recovered
- **THEN** one request for the evaluation location goes out first, it succeeds, the rest ends, and the other sample points are requested in the same refresh

#### Scenario: Offline doesn't start a rest
- **WHEN** the first request of a refresh fails because the device is offline
- **THEN** no further requests start, the outcome is offline, and the next refresh sends its requests as usual

#### Scenario: A day of refusals
- **WHEN** WeatherKit refuses every request from 00:00 to 24:00, the app refreshes every 5 minutes all day, and the rider never asks for a refresh
- **THEN** at most 20 weather requests are sent that day, and each refresh without a request reports the outcome as not authorized
