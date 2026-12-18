# Spec Delta

## Purpose

Shows riders, on a map with an hour-by-hour timeline, which areas around them are Ride, Maybe or Nah under their active profile, built on the device from the same forecasts that drive Today.

## ADDED Requirements

### Requirement: Radar tab
The app SHALL offer a Radar tab alongside Today, Week and Alerts. The Radar screen SHALL show a map of the evaluation location and today's ride radius, the verdict of each area of the radius for a selected hour, and a timeline for choosing that hour. It SHALL use the same active profile, evaluation location and ride radius as Today. Like Today, it SHALL show them as text with no control to change them. The rider changes them in Settings, and the change shows on both screens.

#### Scenario: Opening the Radar tab
- **WHEN** the rider opens the Radar tab at 08:20 with a 25 mi (40 km) radius
- **THEN** the map shows the evaluation location, the 25 mi (40 km) radius, and each area's verdict for the 08:00 hour

#### Scenario: Profile switched in Settings
- **WHEN** the rider switches the active profile in Settings and then opens the Radar tab
- **THEN** the radar's verdicts use the new profile's limits

#### Scenario: No pickers on Radar
- **WHEN** the rider opens the Radar tab
- **THEN** it shows the profile, location and radius, and nothing on Radar changes them

### Requirement: Areas follow the sample points
The Radar screen SHALL divide the ride radius into one area per sample point in the `weather-data` layout, each covering the part of the radius closer to its own sample point than to any other. An area's verdict SHALL come only from its own sample point. The map SHALL NEVER show a verdict for a place by blending or interpolating between sample points. With a local radius, the screen SHALL show only the evaluation location's verdict.

#### Scenario: Nine areas at the default radius
- **WHEN** the ride radius is 25 mi (40 km)
- **THEN** the radar shows nine areas: the evaluation location's and one in each of the eight compass directions

#### Scenario: Seventeen areas at a large radius
- **WHEN** the ride radius is 100 mi (160 km)
- **THEN** the radar shows seventeen areas: the evaluation location's, eight around 50 mi (80 km) out, and eight around 100 mi (160 km) out

#### Scenario: Radar with a local radius
- **WHEN** the ride radius is local
- **THEN** the radar shows only the evaluation location's verdict for the selected hour

### Requirement: Hour-by-hour timeline
The timeline SHALL cover each hour from the current hour through the last hour of today, and SHALL open on the current hour. The rider SHALL be able to select any hour on it, and every area SHALL then show its verdict for that hour. For every hour it covers, the timeline SHALL show how many of the areas are Ride at that hour, and the selected hour SHALL state that count in words. The timeline SHALL identify the hours that fall inside today's ride windows, and, when sun times are available, the hours before sunrise and after sunset. When today has no ride time left (every ride window has ended, or a profile without windows today has no daylight left), the timeline SHALL cover tomorrow from 00:00 to 23:00 instead, say that it shows tomorrow, and open on tomorrow's first ride window or, when tomorrow has none, on sunrise. Selecting an hour SHALL NOT make a forecast request.

#### Scenario: Scrubbing to the evening commute
- **WHEN** it is 08:20 and the rider selects 17:00, and only the west sample point has a hard precipitation breach at 17:00
- **THEN** the west area shows Nah for 17:00, every other area shows its own 17:00 verdict, and no forecast request is made

#### Scenario: Ride window hours on the timeline
- **WHEN** it is 06:10 and today's ride windows are 07:00–09:00 and 16:00–18:00
- **THEN** the 07:00, 08:00, 16:00 and 17:00 hours are identified as ride-window hours

#### Scenario: Ride areas per hour
- **WHEN** the radius is 25 mi (40 km), it is 08:20, and at 08:00 only the SE, S and SW areas are Ride while at 12:00 all nine are
- **THEN** the timeline shows 3 Ride areas for 08:00 and 9 for 12:00, and with 08:00 selected it says "3 of 9 areas Ride"

#### Scenario: Timeline after the last ride
- **WHEN** it is 19:00 and today's last ride window ended at 18:00
- **THEN** the timeline covers tomorrow, says it shows tomorrow, and opens on tomorrow's first ride window

### Requirement: Hourly area verdicts
Each area's verdict for an hour SHALL be its sample point's hourly verdict as `ride-verdict` defines it, under the active profile's limits. Selecting an area SHALL list its breaches for the selected hour in the rider's terms (factor, forecast value and limit, in the rider's units), or say that it's clear. The screen SHALL also say in words which directions are Ride at the selected hour, or that none is. Where a direction has two areas (a radius of 50 mi (80 km) or more), that direction SHALL count as Ride only when both of its areas are Ride. Every area's verdict SHALL be conveyed in words as well as by color.

#### Scenario: Reasons for an area
- **WHEN** units are imperial and the rider selects the west area at 17:00, where gusts are 42 mph (68 km/h) against a 40 mph (64 km/h) hard limit
- **THEN** the area's reasons name gusts, 42 mph and the 40 mph limit

#### Scenario: Clear directions at an hour
- **WHEN** at 17:00 only the N, NE and NW areas have breaches
- **THEN** the screen says it's clear to the E, SE, S, SW and W at 5 PM

#### Scenario: Clear directions at a large radius
- **WHEN** the radius is 100 mi (160 km) and at 17:00 the north area 50 mi (80 km) out is Ride but the north area 100 mi (160 km) out is Nah
- **THEN** the screen doesn't list N among the clear directions at 5 PM, and the near north area still shows Ride

#### Scenario: Area read aloud
- **WHEN** VoiceOver focuses the northwest area while 18:00 is selected and that area is Nah for rain
- **THEN** VoiceOver reads the direction, the hour, "Nah" and rain

### Requirement: Verdict key on the map
Whenever the map shows ride areas, the map itself SHALL carry a key naming what Ride, Maybe, Nah and Can't tell look like, readable with VoiceOver. The key SHALL be part of the map, not a card after it, so it never moves the map or its timeline, and it SHALL leave the map's layer choices visible and usable.

#### Scenario: Key on the map
- **WHEN** the rider opens the Radar tab in Quick glance
- **THEN** the key for Ride, Maybe, Nah and Can't tell is inside the map, and the map's layer choices are still visible and usable

### Requirement: Temperature on each area
Each area SHALL show its sample point's forecast air temperature for the selected hour, in the rider's units and whole degrees, next to its verdict and in its spoken description. An area SHALL show no temperature when its forecast lacks one for that hour or is too old to judge that hour. Temperatures SHALL NOT change any verdict.

#### Scenario: Temperature on each area
- **WHEN** units are imperial and at 17:00 the west point's forecast is 47 °F (8.3 °C) and every other point's is 68 °F (20 °C)
- **THEN** the west area shows 47° and every other area shows 68°

#### Scenario: Temperature in metric
- **WHEN** units are metric and the center point's forecast at the selected hour is 8.3 °C (47 °F)
- **THEN** the center area shows 8°

#### Scenario: Area without a temperature
- **WHEN** the north point's request failed
- **THEN** the north area shows its verdict and no temperature

### Requirement: Missing and stale data on the radar
An area whose sample point has no data for the selected hour SHALL show Unknown, never Ride. The radar SHALL follow the freshness rules of `ride-verdict`: when the forecast is too old for the day shown, every area SHALL show Unknown, and the screen SHALL state the cause and the next step as Today does. The screen SHALL show how long ago the forecast was updated, mark it as based on an older forecast when it is more than 3 hours old, and say when refreshing is paused by the daily budget, when the device is offline, and which directions couldn't be checked.

#### Scenario: Direction that failed to load
- **WHEN** the SW sample point failed to load
- **THEN** the SW area shows Unknown at every hour, and the screen notes that the southwest couldn't be checked

#### Scenario: Radar with an outdated forecast
- **WHEN** the newest forecast was fetched 13 hours ago and can't be refreshed
- **THEN** every area shows Unknown for today, and the screen says the forecast is out of date and offers a refresh

#### Scenario: Radar offline without a forecast
- **WHEN** nothing is cached and the device is offline
- **THEN** no area shows Ride, Maybe or Nah, and the screen says it can't check the weather without a connection

### Requirement: Radar shares Today's forecasts
Opening the Radar tab or returning to it SHALL refresh under the foreground rules of `weather-data`, using the same cached forecasts as Today, so the radar adds no forecast requests beyond those Today would make. The Radar screen SHALL offer a manual refresh under `weather-data`'s manual rule, and SHALL say when the forecast is already up to date.

#### Scenario: Radar right after Today
- **WHEN** the rider views Today, which fetches forecasts, and opens the Radar tab a minute later
- **THEN** the radar uses the same forecasts, and no forecast request is made

### Requirement: Attribution on the radar
The Radar screen SHALL show the weather attribution that `weather-data` requires, for every source whose data the screen shows.

#### Scenario: Radar attribution
- **WHEN** the rider opens the Radar tab
- **THEN** the weather attribution mark and its link are visible on that screen
