## ADDED Requirements

### Requirement: Notifications for days ridden around the clock
For a 24/7 profile, the daily notification SHALL go out every day by default, because every day has a ride window. On a Ride day it SHALL say "Ride: clear all day." instead of a time range. When the forecast is too old, it SHALL say so, as for any day.

#### Scenario: 24/7 morning
- **WHEN** the active profile is 24/7, notifications are on at 06:30 for ride-window days, and today is clear
- **THEN** notifications go out on every day of the week, and today's says "Ride: clear all day."
