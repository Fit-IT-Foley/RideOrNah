## MODIFIED Requirements

### Requirement: Background refresh before delivery
The system SHALL ask iOS for a background refresh starting about 15 minutes before the next notification time, and SHALL ask for at most one background refresh per notification: once that refresh's start time has passed, it SHALL ask for the next notification's refresh instead. When it runs, it SHALL fetch under the background rules in `weather-data` and rebuild the pending notifications. Delivery SHALL NEVER depend on this refresh succeeding.

#### Scenario: Refresh runs in time
- **WHEN** the last fetch was more than 2 hours earlier and iOS grants a background refresh at 06:15 for a 06:30 notification
- **THEN** the notification is rebuilt from the 06:15 forecast

#### Scenario: Once per notification
- **WHEN** the background refresh for a 06:30 notification runs at 06:16, and the app is opened at 06:20
- **THEN** the next background refresh asked of iOS starts at 06:15 the next day, and none is asked for again before 06:30
