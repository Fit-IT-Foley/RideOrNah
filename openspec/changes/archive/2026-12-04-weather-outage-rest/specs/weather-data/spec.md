# Spec Delta

## ADDED Requirements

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
