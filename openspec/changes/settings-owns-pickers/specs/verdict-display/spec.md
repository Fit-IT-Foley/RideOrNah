## ADDED Requirements

### Requirement: Profile, location and radius in Settings
Today SHALL show the active profile, the evaluation location and the ride radius as text, with no control to change them. The rider SHALL switch the active profile, choose the evaluation location and set the active profile's radius in Settings only. After a change, the verdict SHALL update right away from cached forecasts when they cover the new choice, and otherwise after fetching. There SHALL be no today-only radius: every verdict uses the active profile's radius.

#### Scenario: No pickers on Today
- **WHEN** the rider opens Today
- **THEN** it shows the profile, location and radius, such as "My Bike", "Current location" and 25 mi (40 km), and nothing on Today changes them

#### Scenario: Choosing the radius in Settings
- **WHEN** the rider sets the radius to Local in Settings and closes Settings
- **THEN** Today shows Local as the radius

#### Scenario: Switching to a smaller radius
- **WHEN** the rider changes the radius in Settings from 25 mi (40 km) to 10 mi (16 km)
- **THEN** the verdict updates, using cached data if available

## MODIFIED Requirements

### Requirement: Day rollover
When the app stays open across local midnight, the Today screen SHALL switch to the new day and re-evaluate without the rider having to act.

#### Scenario: Midnight with the app open
- **WHEN** the app is open on Today at 23:59 and the clock passes midnight
- **THEN** Today shows the new day's verdict with the profile's radius

## REMOVED Requirements

### Requirement: Changing profile, location and radius from Today
**Reason**: TestFlight feedback asked for the profile, location and radius to live only in Settings.
**Migration**: Use the Riding section in Settings. The today-only radius is gone; set the profile's radius instead.
