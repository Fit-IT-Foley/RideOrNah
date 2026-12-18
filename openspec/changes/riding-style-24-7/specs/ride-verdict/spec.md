## ADDED Requirements

### Requirement: Round-the-clock ride windows
A ride window SHALL be able to end at midnight (24:00). A window from 00:00 to 24:00 SHALL cover every hour of its day, darkness included, and SHALL be judged like any other window. For the current day, a window that covers the whole day SHALL count only the hours that haven't ended, and SHALL NOT end before midnight, so today never reports "no daylight remaining" or "no ride windows remaining". When forecast hours are missing, the window SHALL be Unknown, as for any window.

#### Scenario: Midnight to midnight
- **WHEN** tomorrow has a 00:00–24:00 window, sunset is at 20:00, and it drops below freezing on damp roads at 03:00
- **THEN** all 24 of tomorrow's hours are evaluated, and tomorrow is Nah with ice risk at 3 AM among its reasons

#### Scenario: Window ending at midnight
- **WHEN** a ride window runs 21:00–24:00
- **THEN** the 21:00, 22:00 and 23:00 hours are evaluated

#### Scenario: Late evening around the clock
- **WHEN** it is 22:15 on a day with a 00:00–24:00 window, after a 20:00 sunset
- **THEN** only the 22:00 and 23:00 hours are evaluated, and today has a verdict instead of "no daylight remaining"
