# Spec Delta

## MODIFIED Requirements

### Requirement: Current conditions
The Today screen SHALL show the air temperature, feels-like temperature and precipitation chance at the evaluation location, in the rider's units. Air and feels-like temperatures SHALL come from the weather service's current conditions when they were measured no more than 60 minutes ago. Otherwise, and for any value the current conditions lack, they SHALL come from the current hour's forecast. Precipitation chance SHALL always come from the current hour's forecast. A value that neither source includes SHALL be shown as unavailable. Current conditions SHALL NOT change any verdict.

#### Scenario: Current hour values
- **WHEN** units are imperial, there are no current conditions, and the current hour is 54 °F (12.2 °C) air, 51 °F (10.6 °C) feels-like, with an 80% rain chance
- **THEN** Today shows 54°, 51° and 80%

#### Scenario: Measured now
- **WHEN** units are imperial, it's 9:52 AM, the 9 AM forecast is 27 °F (−2.8 °C) air with a 10% rain chance, and current conditions measured at 9:50 AM are 35 °F (1.7 °C) air and 30 °F (−1.1 °C) feels-like
- **THEN** Today shows 35°, 30° and 10%

#### Scenario: Old reading
- **WHEN** units are imperial, it's 11:30 AM, the current hour is 40 °F (4.4 °C) air and 36 °F (2.2 °C) feels-like, and the latest current conditions were measured at 9:50 AM
- **THEN** Today shows 40° and 36°
