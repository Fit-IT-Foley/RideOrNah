# Proposal

## Why

TestFlight feedback (16 Dec 2026): "I don't want my bike my Current Location in my range to be a drop-down here. I want those to exclusively live in the settings screen." Today and Radar both have profile, location and radius chips that open pickers. The radius chip sets a today-only radius, a second radius the rider has to keep track of.

The same feedback asks for "I should be able to click notifications then navigate to schedule". Settings has no way to reach the notification time and days. They're only on the Alerts tab.

## What Changes

- Today and Radar show the active profile, the evaluation location and the ride radius as text. They no longer offer pickers for them.
- Settings gets a Riding section with the profile, location and radius pickers. The radius picker sets the active profile's radius.
- The today-only radius override is gone. Every verdict, notification and widget uses the active profile's radius. An override saved by an earlier version still loads and is ignored.
- Settings gets a Notifications entry that opens the existing notification settings: the switch, time, days and where it checks the weather. It's the same screen as the Alerts tab, so a change in one place shows in the other.

## Capabilities

### New Capabilities
- None.

### Modified Capabilities
- `verdict-display`: the profile, location and radius are changed in Settings, not on Today. Day rollover no longer clears an override.
- `ride-notifications`: notifications use the profile's radius, and Settings opens the notification settings.
- `widgets`: widgets use the profile's radius.
- `ride-locations` and `ride-radar` are still in unarchived changes (`rider-preferences` and `ride-radar`), so their specs and tasks are edited there directly.

## Impact

- Code: `Preferences` loses `todayRadius`, `setTodayRadius` and `clearExpiredOverrides`, and gains `radius` and `setRadius`. `PlaceChips`, `ChoicePicker` and `Chip` are replaced by a read-only `RidingLine`. `SettingsView` gains the Riding section and the Notifications link.
- Stored data: old preferences and iCloud values with a `todayRadius` key still decode. The key is ignored.
- WeatherKit requests: none added. Changing the radius in Settings fetches as the Today radius chip did.
- Privacy: none.
