## MODIFIED Requirements

### Requirement: Ride windows on Today
The Today screen SHALL list today's ride windows in time order, each with its time range and verdict. Ended windows SHALL be labelled as ended. When the active profile has windows but none today, the screen SHALL note that no ride is planned today and show the daylight-hours verdict. When the profile has no windows at all (the Anytime preset), the screen SHALL show the daylight-hours verdict without that note.

Once today's ride windows or daylight are over, and from midnight until 2 AM, Today SHALL show tonight's call instead: Ride, Maybe or Nah for the hours from now until 2 AM, darkness included, judged with the rider's limits like a ride window. It SHALL be labelled "Tonight's call", with the summary "Clear until 2 AM" for Ride or the worst breach otherwise, and that night's reasons. Beside it, Today SHALL show the next daytime verdict: tomorrow's, or between midnight and 2 AM the coming day's, labelled "Later today". From 2 AM, Today SHALL show the daytime verdict. Today SHALL NOT show "Done" in place of a verdict. Notifications, widgets and the watch SHALL keep showing the daytime verdict.

#### Scenario: Done for today
- **WHEN** it is 19:00, today's last window ended at 18:00, and the night is mild and dry
- **THEN** Today shows "Tonight's call", Ride with "Clear until 2 AM", today's windows as ended, and tomorrow's verdict

#### Scenario: Call after dark
- **WHEN** the active profile has no ride windows, it is 20:40 after a 20:00 sunset, and it drops below freezing from 23:00
- **THEN** Today shows "Tonight's call" as Nah, with the cold from 11 PM as the reason, and never "Done"

#### Scenario: Call after midnight
- **WHEN** it is 00:30
- **THEN** Today shows "Tonight's call" for the hours until 2 AM, and the coming day's verdict labelled "Later today"

#### Scenario: Daytime call from 2 AM
- **WHEN** it is 02:00 and today's ride windows are ahead
- **THEN** Today shows "Today's call" for today's ride windows

#### Scenario: Anytime rider
- **WHEN** the active profile has no ride windows
- **THEN** Today shows the sunrise-to-sunset verdict with no "no ride planned" note
