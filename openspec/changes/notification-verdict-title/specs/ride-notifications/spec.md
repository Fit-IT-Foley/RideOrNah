# Spec Delta

## MODIFIED Requirements

### Requirement: Notification content
Each notification SHALL state the verdict for that day as its title, worded as the day's call: "Ride today", "Maybe today" or "Nah today". The verdict is for the active profile, at the background location source, using that day's radius override when one is set. The body SHALL give the detail without repeating the verdict word. For Ride, it SHALL list the ride windows that are clear. For Maybe and Nah, it SHALL give the most severe reason with its time, and the clear directions if there are any.

#### Scenario: Maybe morning
- **WHEN** units are imperial, the day's verdict is Maybe because of gusts up to 34 mph (55 km/h) to the west from 4 to 7 PM, and the south is clear
- **THEN** the notification's title is "Maybe today", and its body names gusts, 34 mph, the west, 4–7 PM, and the south as clear

#### Scenario: Ride morning
- **WHEN** the day's verdict is Ride, with windows 7–9 AM and 4–6 PM
- **THEN** the notification's title is "Ride today", and its body lists 7–9 AM and 4–6 PM as clear

#### Scenario: Nah morning
- **WHEN** the day's verdict is Nah because rain is likely all morning
- **THEN** the notification's title is "Nah today", and its body gives the rain and its time

### Requirement: Honest forecast age
When the forecast behind a notification will be more than 3 hours old at delivery, the notification body SHALL say when that forecast is from. When it will be more than 12 hours old at delivery, or no forecast covers the day, the notification SHALL NOT state a verdict in its title or body: its title SHALL be "No call yet" and its body SHALL ask the rider to open the app for today's verdict.

#### Scenario: Last night's forecast
- **WHEN** a 06:30 notification is built from a 21:00 forecast (9.5 hours old at delivery)
- **THEN** it states the verdict and notes it's based on last night's forecast

#### Scenario: Too old
- **WHEN** a notification would be built from a forecast more than 12 hours old at delivery
- **THEN** its title is "No call yet", it says to open the app for today's verdict, and it states no verdict
