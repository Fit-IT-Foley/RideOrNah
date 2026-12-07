# Spec Delta

## MODIFIED Requirements

### Requirement: No backend and no data collection
The app SHALL work without any server operated by the developer. It SHALL NOT create user accounts, and SHALL NOT include analytics, advertising, attribution or crash-reporting code.

Its only network destinations SHALL be:
- Apple services: WeatherKit, the App Store and StoreKit, Apple Maps for place search, map display and naming places, and the user's own iCloud.
- Three free radar map services, used only for the Radar tab's rain and storm paths:
  - the Iowa Environmental Mesonet (mesonet.agron.iastate.edu)
  - Environment and Climate Change Canada's MSC GeoMet (geo.weather.gc.ca)
  - the National Weather Service's map services (mapservices.weather.noaa.gov)

A radar map service SHALL receive only four things: the map tile or area requested, the radar layer, the frame time, and a User-Agent naming the app and its support contact. No cookies SHALL be sent to it or kept from it. Web pages, such as the privacy policy, SHALL open in Safari rather than inside the app.

#### Scenario: Network destinations
- **WHEN** the app is exercised through every feature while its network traffic is recorded
- **THEN** every request goes to an Apple-operated domain, except rain-tile and frame-time requests to mesonet.agron.iastate.edu, geo.weather.gc.ca or mapservices.weather.noaa.gov, made while the Radar tab is on screen with Live radar or storm paths showing

#### Scenario: Privacy label
- **WHEN** the App Store privacy details are prepared
- **THEN** they list Coarse Location as not linked to the user, not used for tracking, and used for app functionality, because radar map services can log the map area viewed. No other data type is listed, and the app is "Data Not Used to Track You"

#### Scenario: What a radar service receives
- **WHEN** a rain tile or frame time is requested from any of the three radar map services
- **THEN** the request carries only the tile or map area, the radar layer, the frame time and the app's User-Agent. It carries no cookie, device identifier, API key, rider setting or rider coordinates, and no cookie it returns is stored

### Requirement: Privacy manifest
The app bundle SHALL include a privacy manifest. It SHALL declare no tracking and no tracking domains. Its only collected data type SHALL be Coarse Location, not linked to the user, not used for tracking, and used for app functionality, matching the App Store label. It SHALL declare an approved reason for each required-reason API the app uses.

#### Scenario: Manifest present in build
- **WHEN** a release build of the app is produced
- **THEN** the bundle contains a privacy manifest with tracking disabled and Coarse Location as its only collected data type, not linked and not used for tracking, for app functionality
