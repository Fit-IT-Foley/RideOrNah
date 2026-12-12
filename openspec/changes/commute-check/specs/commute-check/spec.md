# Spec Delta

## Purpose

Tells a commuting rider whether they can ride to work and ride home on each workday, from the weather along the way at the times they actually ride.

## ADDED Requirements

### Requirement: Commute setup
The rider SHALL be able to set up one commute with: a Home and a Work place chosen from their saved places, the weekdays they work (at least one), the time they leave for work, the time they leave work, and how long the ride takes, from 5 to 120 minutes (default 30). The commute SHALL be off until the rider sets it up, and the rider SHALL be able to turn it off or remove it. Home and Work SHALL be different places. The commute SHALL be stored with the rider's preferences and sync through their own iCloud when sync is on.

#### Scenario: Setting up a commute
- **WHEN** the rider has saved Home and Work, and sets a commute for Monday to Friday, leaving at 07:30 and at 17:00, with a 40-minute ride
- **THEN** the commute is saved with those days, times and length

#### Scenario: Commute without saved places
- **WHEN** the rider starts a commute setup with no saved Work place
- **THEN** the setup asks them to save a Work place first, and no commute is saved

#### Scenario: Home and Work the same place
- **WHEN** the rider picks the same saved place for Home and Work
- **THEN** the commute can't be saved, and the setup says Home and Work must differ

#### Scenario: Commute removed
- **WHEN** the rider removes their commute
- **THEN** no commute call is shown on any day, and no route point is requested

### Requirement: Route points
The system SHALL sample the commute along the straight line between Home and Work: Home, Work, and evenly spaced points between them so that no two neighboring points are more than 10 mi (16 km) apart, with at most 8 points in all. When 8 points can't keep that spacing, the 8 points SHALL be evenly spaced. Route points SHALL be rounded and fetched like any other sample point under `weather-data`, reusing a forecast already fetched for the same rounded coordinate, and SHALL count toward the same daily request budget.

#### Scenario: A 22-mile commute
- **WHEN** Work is 22 mi (35 km) from Home
- **THEN** the route has 4 points: Home, two evenly spaced points between, and Work

#### Scenario: A short commute
- **WHEN** Work is 6 mi (10 km) from Home
- **THEN** the route has 2 points: Home and Work

#### Scenario: A very long commute
- **WHEN** Work is 120 mi (193 km) from Home
- **THEN** the route has 8 evenly spaced points from Home to Work

#### Scenario: Route point shared with the ride radius
- **WHEN** Home is the evaluation location and its forecast was fetched 5 minutes ago
- **THEN** the Home route point reuses that forecast and no request is made for it

### Requirement: Commute calls
For every workday in the outlook, the system SHALL give two calls: **To work**, covering the time from leaving for work until the ride's length has passed, and **Home**, covering the same from leaving work. Each call SHALL be the worst hourly verdict, under `ride-verdict`'s rules for one point and one hour and the active profile's limits, across every route point and every forecast hour the ride overlaps. Daylight and ride windows SHALL NOT limit which hours are judged. Each call SHALL list its breaches with the factor, forecast value and limit in the rider's units, and where (Home, Work, or the distance from Home) and when. Days that aren't workdays SHALL have no commute calls. A ride already over today SHALL show its call as past rather than drop it.

When a route point has no forecast for an hour the ride overlaps, or the forecast is too old under `ride-verdict`'s freshness rules, that call SHALL be Unknown, unless a breach elsewhere already makes it Nah. A call SHALL never be Ride unless every route point has fresh data for every hour the ride overlaps.

#### Scenario: Rain on the way home
- **WHEN** the commute leaves at 07:30 and 17:00 with a 40-minute ride, every route point is clear in the morning, and the point 10 mi (16 km) from Home has rain likely at 17:00
- **THEN** To work is Ride, and Home is Nah, naming rain, 10 mi from Home and 5 PM

#### Scenario: A ride across two hours
- **WHEN** the rider leaves for work at 07:40 with a 30-minute ride, and gusts at Work breach a hard limit only at 08:00
- **THEN** To work is Nah, because the ride overlaps the 07:00 and 08:00 hours

#### Scenario: Commute before sunrise
- **WHEN** the rider leaves for work at 06:00 in December, before sunrise, and every route point is clear
- **THEN** To work is Ride; darkness alone doesn't block a commute call

#### Scenario: Missing route point
- **WHEN** the forecast request for the Work point fails and every other point is clear for the ride home
- **THEN** Home is Unknown, and says the forecast for Work is missing

#### Scenario: Missing point with a breach elsewhere
- **WHEN** the forecast for Work is missing and Home has thunderstorms forecast for the ride to work
- **THEN** To work is Nah for thunderstorms at Home

#### Scenario: Day off
- **WHEN** the commute is set for Monday to Friday and the rider looks at Saturday in the outlook
- **THEN** Saturday shows no commute calls

### Requirement: Commute calls in words
Every commute call SHALL be conveyed in words as well as any color or symbol, including its leg (To work or Home), its time, its verdict and its main reason, so VoiceOver reads it in full.

#### Scenario: Commute call read aloud
- **WHEN** VoiceOver reaches the Home call from the rain scenario
- **THEN** it reads "Home, 5 PM: Nah. Rain likely 10 miles from Home"
