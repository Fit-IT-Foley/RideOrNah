## ADDED Requirements

### Requirement: Days ridden around the clock
When today has a ride window from midnight to midnight (the 24/7 style), Today SHALL show "Today's call" for the hours left until midnight, darkness included, at any hour. It SHALL NOT show "Tonight's call" or "Done". For Ride, the summary SHALL be "Clear until midnight". The window SHALL be listed as "All day". In the outlook, a Ride day with a midnight-to-midnight window SHALL read "Clear around the clock", and the day detail SHALL list its hours under "All day". When the forecast is missing or too old, Today SHALL show the usual Unknown state.

#### Scenario: 24/7 rider in the evening
- **WHEN** the active profile is 24/7, it is 22:00 after sunset, and the night is clear
- **THEN** Today shows "Today's call", Ride with "Clear until midnight", and one window "All day", never "Tonight's call"

#### Scenario: 24/7 rider after midnight
- **WHEN** the active profile is 24/7 and it is 00:30
- **THEN** Today shows "Today's call" for the hours from now until midnight, with no "Later today" card

#### Scenario: 24/7 week
- **WHEN** the active profile is 24/7 and tomorrow is clear
- **THEN** tomorrow's outlook row reads "Clear around the clock", and its detail lists all 24 hours under "All day"
