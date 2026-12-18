## ADDED Requirements

### Requirement: Notifications from Settings
Settings SHALL have a Notifications entry that opens the notification settings: the daily notification switch, its time, its days and where it checks the weather. They SHALL be the same settings as the Alerts tab, so a change in either place shows in both.

#### Scenario: Notifications from Settings
- **WHEN** the rider opens Settings, selects Notifications and turns the daily notification on
- **THEN** the notification time and days are shown, and the rider can change the days there

## MODIFIED Requirements

### Requirement: Notification content
Each notification SHALL state the verdict word for that day, for the active profile, at the background location source, using the active profile's radius. For Ride, it SHALL list the ride windows that are clear. For Maybe and Nah, it SHALL give the most severe reason with its time, and the clear directions if there are any.

#### Scenario: Maybe morning
- **WHEN** units are imperial, the day's verdict is Maybe because of gusts up to 34 mph (55 km/h) to the west from 4 to 7 PM, and the south is clear
- **THEN** the notification states "Maybe" and names gusts, 34 mph, the west, 4–7 PM, and the south as clear

#### Scenario: Ride morning
- **WHEN** the day's verdict is Ride, with windows 7–9 AM and 4–6 PM
- **THEN** the notification states "Ride" and lists 7–9 AM and 4–6 PM as clear

### Requirement: Always scheduled ahead
The system SHALL keep notifications scheduled for the next 3 selected days at all times, using the newest forecast available. It SHALL rebuild every pending notification whenever a new forecast is fetched, or when the profile (its radius included), location source or notification settings change.

#### Scenario: No background time granted
- **WHEN** iOS runs no background refresh overnight, and the app last fetched at 21:00 the previous evening
- **THEN** the 06:30 notification still arrives, built from the 21:00 forecast

#### Scenario: Settings change
- **WHEN** the rider moves the notification time from 06:30 to 05:45
- **THEN** all pending notifications are rescheduled for 05:45 with current content
