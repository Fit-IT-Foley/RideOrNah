## ADDED Requirements

### Requirement: Looking ahead in Live radar
Live radar's time bar SHALL continue past Latest with one stop per hour for the next 12 or 24 hours, so the rider can look ahead without leaving Live radar. The rider SHALL choose 12 or 24 hours in Settings, with the Live radar choices, and the default SHALL be 12. Forecast stops SHALL stay hourly whatever step past rain uses. At a forecast stop, the map SHALL show each ride area's forecast verdict and temperature for that hour, as Quick glance does, and the time SHALL be labelled as a forecast. A forecast stop SHALL NOT show rain imagery or storm paths, and SHALL say that rain is only shown up to Latest. Play SHALL run through the observed hour and then the forecast hours. Forecast stops SHALL use the forecast the app already holds and SHALL NOT make any radar or weather request. While Live radar has no frame to show, the forecast stops SHALL still work.

#### Scenario: Looking 3 hours ahead
- **WHEN** Live radar shows the 8:40 AM frame and the rider drags the time bar to +3 h
- **THEN** the map shows each ride area's forecast verdict and temperature for 11 AM, labelled as a forecast, with no rain drawn

#### Scenario: Forecast stops need no requests
- **WHEN** the rider moves through every forecast stop
- **THEN** no radar tile, radar listing or weather request is made

#### Scenario: Playing into the forecast
- **WHEN** the rider taps Play on Live radar
- **THEN** it runs through the last hour of observed rain, then each forecast hour to +12 h, and stops there

#### Scenario: Looking 24 hours ahead
- **WHEN** the rider has chosen 24 hours in Settings
- **THEN** Live radar's time bar runs to +24 h, one stop per hour, and the last stop shows each ride area's forecast verdict for that hour tomorrow

#### Scenario: Look-ahead default
- **WHEN** the rider hasn't chosen how far ahead to look
- **THEN** Live radar's time bar runs to +12 h

#### Scenario: Forecast stops without radar
- **WHEN** every rain service is failing and the rider drags to +2 h
- **THEN** the map shows each ride area's forecast verdict for that hour
