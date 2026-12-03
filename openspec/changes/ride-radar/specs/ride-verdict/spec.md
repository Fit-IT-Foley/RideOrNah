# Spec Delta

## ADDED Requirements

### Requirement: Hourly verdict at a sample point
The system SHALL produce a verdict for any single forecast hour in the outlook at any single sample point, applying the active profile's enabled limits with the same factor rules used for evaluated hours: precipitation and storms, temperature and humidity, wind and gusts, UV, wet roads (from that point's own earlier hours), ice risk, visibility and fog, and official alerts covering that point. It SHALL list that hour's breaches at that point. Ride windows and daylight SHALL NOT limit which hours can be evaluated this way. When the point lacks precipitation chance, air temperature, feels-like temperature or sustained wind for that hour, its verdict for that hour SHALL be Unknown, unless an official alert covering that point makes it Nah. The freshness rules of "Missing and stale data never yields Ride" SHALL apply: an hour today is Unknown when the forecast is more than 12 hours old, and an hour on a later day is Unknown when it is more than 24 hours old.

#### Scenario: One point's hour
- **WHEN** the hard precipitation-chance limit is 60%, the west point shows 70% at 17:00, and the evaluation location shows 10% with nothing else breached
- **THEN** the west point's 17:00 verdict is Nah with a precipitation breach, and the evaluation location's 17:00 verdict is Ride

#### Scenario: Wet roads at one point
- **WHEN** wet-road duration is 2 hours at the soft level, rain at the north point ends at 14:00, and nothing else is breached there
- **THEN** the north point's 15:00 verdict is Maybe for wet roads, and its 16:00 verdict is Ride

#### Scenario: Point without data for an hour
- **WHEN** the east point has no air temperature for the 17:00 hour
- **THEN** the east point's 17:00 verdict is Unknown

#### Scenario: Alert at a point without data
- **WHEN** the east point has no air temperature for the 17:00 hour and a severe official alert covers the east point at 17:00
- **THEN** the east point's 17:00 verdict is Nah with an alert breach

#### Scenario: Hour outside the ride windows
- **WHEN** the only ride window is 07:00–09:00, the window is clean, and the evaluation location has a hard gust breach at 20:00
- **THEN** the evaluation location's 20:00 hourly verdict is Nah, and the day verdict stays Ride
