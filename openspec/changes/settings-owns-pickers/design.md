# Design

## Context

`PlaceChips` on Today and Radar open `ChoicePicker` sheets for the profile, the evaluation location and a today-only radius (`Preferences.todayRadius`). Settings can activate a profile from the profile editor and set each profile's default radius, but can't choose the evaluation location. The notification settings are `AlertsView`, shown only as the Alerts tab.

## Decisions

- **One radius.** Drop the today-only override rather than move it to Settings. A radius that resets at midnight makes sense next to the verdict, not buried in Settings. `Preferences.radius` is the active profile's radius, and `setRadius` saves it to that profile, so it syncs like any profile edit.
- **Old data.** `todayRadius` leaves `Preferences` and the iCloud `Shared` value. Both decoders ignore unknown keys, so an old save or an older device's iCloud value still loads, and the override is ignored. A newer save simply has no such key, which older versions already read as nil.
- **Read-only line.** Today and Radar keep showing the profile, place and radius, as "Today verdict at a glance" requires, in a `RidingLine` with no action. VoiceOver reads it with "Change them in Settings."
- **Riding section in Settings.** Three pickers at the top of Settings: Profile (`activate`), Location (`choose`), Radius (`setRadius`). Each change starts a foreground refresh, as the chips did. The profile list and editor stay as they are.
- **Notifications link.** A `NavigationLink` to `AlertsView`, titled Notifications. No copy of the settings, so the Alerts tab and Settings always agree.

## Risks

- Riders who used the today-only radius now change the profile's radius and have to change it back. The owner asked for fewer controls, so this is accepted.
