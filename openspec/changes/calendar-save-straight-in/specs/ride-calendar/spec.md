## MODIFIED Requirements

### Requirement: Adding through the system editor
When calendar access is off or restricted, or saving straight in fails, choosing "Add to Calendar" SHALL open the system event editor, pre-filled with: the title "Ride" followed by the profile name; the opportunity's start and end; the evaluation location's name; and notes summarizing the forecast and when it was fetched, with a reminder to check RideOrNah before leaving. The rider SHALL be able to edit, save or cancel. Opening the editor SHALL NOT request calendar permission. The system SHALL NEVER read, modify or delete calendar events.

#### Scenario: Saving a ride
- **WHEN** calendar access is off, and the rider taps "Add to Calendar" for Saturday 11:00–17:30 and saves in the editor
- **THEN** the editor reports the event saved, the suggestion is marked added, and no calendar permission prompt has appeared

#### Scenario: Cancelling
- **WHEN** the rider cancels the editor
- **THEN** nothing is added, and the suggestion remains available

## ADDED Requirements

### Requirement: Saving straight in
While the rider allows calendar access, choosing "Add to Calendar" SHALL save the ride straight into the rider's chosen calendar, or their default calendar when none is chosen, with the same title, start, end, location and notes as the editor, without showing an editor, and SHALL mark the suggestion added. The system SHALL request write-only calendar access only, at most once, the first time the rider adds a suggestion or picks a calendar, and SHALL NEVER request it at launch. The app SHALL declare no full calendar access. The system SHALL only add new events, and SHALL NEVER read, modify or delete calendar events. When access is declined or restricted, Alerts SHALL say that calendar access is off, that "Add to Calendar" opens the calendar editor instead, and that access can be turned on in Settings.

#### Scenario: One-tap save
- **WHEN** the rider allows calendar access and taps "Add to Calendar" for Saturday 11:00–17:30
- **THEN** a "Ride · My Bike" event for 11 AM–5:30 PM is saved to the chosen calendar, no editor appears, and the suggestion is marked added

#### Scenario: Asking on first save
- **WHEN** the rider has never been asked for calendar access and taps "Add to Calendar"
- **THEN** the app asks for write-only access once, and saves the ride straight in when it's allowed

#### Scenario: Never asked at launch
- **WHEN** the app launches with ride suggestions on and calendar access never asked
- **THEN** no calendar permission request is made

#### Scenario: Access declined
- **WHEN** the rider declined calendar access and taps "Add to Calendar"
- **THEN** the system event editor opens pre-filled, no permission request is made, and Alerts says calendar access is off and how to turn it on

#### Scenario: Save fails
- **WHEN** saving straight in fails
- **THEN** the system event editor opens pre-filled instead, and the suggestion isn't marked added until the rider saves there

#### Scenario: Write-only permission declared
- **WHEN** the app is built
- **THEN** it carries a write-only calendar purpose string and no full calendar access purpose string

### Requirement: Choosing the calendar
While ride suggestions are on, Alerts SHALL show which calendar rides are saved to, "Default calendar" until the rider picks one, and SHALL let the rider pick another writable calendar with the system calendar chooser. Picking SHALL ask for write-only access first when it was never asked, and SHALL NOT open the chooser while access is off. The choice SHALL stay on this device and SHALL NOT sync. When the picked calendar no longer exists, rides SHALL be saved to the default calendar.

#### Scenario: Picking a calendar
- **WHEN** the rider picks their "Rides" calendar in Alerts and then taps "Add to Calendar"
- **THEN** Alerts shows "Rides", and the ride is saved to "Rides"

#### Scenario: Picking asks first
- **WHEN** the rider has never been asked for calendar access and taps "Save rides to"
- **THEN** the app asks for write-only access once, opens the chooser only if it's allowed, and otherwise says calendar access is off

#### Scenario: Picked calendar gone
- **WHEN** the rider's picked calendar has been deleted and they tap "Add to Calendar"
- **THEN** the ride is saved to the default calendar
