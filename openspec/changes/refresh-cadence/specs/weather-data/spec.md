## MODIFIED Requirements

### Requirement: Forecast reuse and refresh intervals
The system SHALL reuse a cached forecast for a sample point instead of requesting a new one when the cached forecast is younger than the refresh interval for the purpose of the request: 30 minutes while the app is in the foreground, 2 hours for background refreshes and widgets, and 15 minutes for a refresh the rider explicitly requests.

#### Scenario: Reopening the app
- **WHEN** the rider opens the app 20 minutes after the last fetch
- **THEN** cached forecasts are used and no weather request is made

#### Scenario: Reopening after 40 minutes
- **WHEN** the rider opens the app 40 minutes after the last fetch, with a ride radius of 25 mi (40 km)
- **THEN** nine weather requests are made, one per sample point, and the forecast is fetched now

#### Scenario: Pull to refresh too soon
- **WHEN** the rider requests a refresh 10 minutes after the last fetch
- **THEN** no request is made, and the result reports the forecast as already current

#### Scenario: Widget refresh
- **WHEN** a widget needs data 90 minutes after the last fetch
- **THEN** cached forecasts are used and no weather request is made

## ADDED Requirements

### Requirement: Refresh cadence on screen
The app SHALL refresh the forecast under the foreground rule when it launches, when it returns to the foreground, and every 30 minutes while it stays in the foreground. A refresh on return SHALL fetch only when the forecast has gone stale, that is, when it is 30 minutes old or more; otherwise the next refresh SHALL come 30 minutes after the last fetch. When a refresh brings no new forecast (offline, the weather service resting, or the daily budget spent), the next refresh SHALL come 30 minutes after that attempt, so the app asks at most twice an hour. These refreshes SHALL follow the daily request budget and the rest of a failing weather service like any other. The app SHALL make no on-screen refresh while it is in the background or the device is locked, and SHALL fetch nothing while the rider has no subscription. When a refresh fails, the screen SHALL keep the freshest cached forecast with its age, or show no verdict when nothing is cached, as `Failure reporting` describes.

#### Scenario: Open for an hour
- **WHEN** the app fetches at 08:00 with a ride radius of 25 mi (40 km) and stays on screen until 09:05
- **THEN** it refreshes at 08:30 and 09:00, fetching all nine sample points each time

#### Scenario: Back on screen soon after a fetch
- **WHEN** the app fetched at 08:00, went to the background, and comes back at 08:20
- **THEN** no request is made at 08:20, and the next refresh is at 08:30 if the app is still on screen

#### Scenario: Back on screen after the forecast went stale
- **WHEN** the app fetched at 08:00, went to the background, and comes back at 08:40
- **THEN** it refreshes at 08:40, and the next refresh is at 09:10 if the app is still on screen

#### Scenario: On screen while WeatherKit rests
- **WHEN** WeatherKit rests from 08:55 until 11:00 and the app stays on screen from 09:00 to 10:05 with nothing cached
- **THEN** refreshes come only at 09:00, 09:30 and 10:00, none sends a weather request, and each reports the weather service as unavailable

#### Scenario: On screen with the budget spent
- **WHEN** 150 requests have been made today, a 3-hour-old forecast is cached, and the app stays on screen for an hour
- **THEN** no request is made, the cached forecast is used, and every refresh is flagged budget-limited

#### Scenario: Away or without access
- **WHEN** the app goes to the background at 08:10 for two hours, or the rider has no subscription while it is on screen
- **THEN** no on-screen refresh fetches anything while it is away, and without a subscription no forecast is fetched or shown
