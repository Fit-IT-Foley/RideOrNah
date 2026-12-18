# Spec Delta

## Purpose

Lets riders in North America see observed rain from weather radar on the Radar tab, with storm paths and a plain-words summary, from free services allowed in a paid app. None of it ever changes the Ride, Maybe and Nah areas.

## ADDED Requirements

### Requirement: Two Radar views
The Radar screen SHALL offer two views:
- **Quick glance** shows the Ride, Maybe and Nah areas, as `ride-radar` specifies.
- **Live radar** shows observed precipitation from weather radar over the same map.

Quick glance SHALL draw no rain. Each time the app starts, Radar SHALL open on the rider's default view: Live radar, unless the rider has chosen Quick glance in Settings. Switching views on the Radar screen SHALL NOT change the default. Choosing a new default in Settings SHALL show that view. Each view SHALL offer its own map layers and remember them across launches:
- Quick glance: storm paths.
- Live radar: ride areas and storm paths.

Roads and towns from the base map SHALL always show in both views; roads are not a layer the rider can turn off.

In Live radar, ride areas show each area's outline and its verdict for the current hour over the rain, and the map carries the verdict key as Quick glance does (see `ride-radar`). While ride areas are on, selecting an area SHALL list its reasons for the current hour, as Quick glance does for the selected hour (see `ride-radar`); while they are off, no area reasons are shown. Switching views SHALL stop any playback. Live radar SHALL need access like the rest of the radar: while the radar is locked, Live radar isn't offered and no rain tile is requested.

#### Scenario: Radar opens on Live radar
- **WHEN** a rider with access opens the Radar tab for the first time, at Denver with every rain service working
- **THEN** Live radar is shown, on the newest observed rain

#### Scenario: Opening Live radar
- **WHEN** the evaluation location is Denver, every rain service is working, and the rider switches to Live radar
- **THEN** the map shows the newest observed rain, the time it was observed, and the credit of the service it came from

#### Scenario: Switching views keeps the default
- **WHEN** the default view is Live radar, and the rider switches to Quick glance, quits the app, and later opens the Radar tab again
- **THEN** Live radar is shown

#### Scenario: Quick glance as the default view
- **WHEN** the rider chooses Quick glance as the Radar default view in Settings, with storm paths off in Quick glance, and later starts the app and opens the Radar tab
- **THEN** Quick glance is shown, no rain is drawn, and no rain tile is requested

#### Scenario: Verdict key in Live radar
- **WHEN** the rider turns ride areas on in Live radar
- **THEN** the map carries the key for Ride, Maybe, Nah and Can't tell, and with ride areas off it carries no verdict key

#### Scenario: Layers kept per view
- **WHEN** the rider turns ride areas on in Live radar, switches to Quick glance and back
- **THEN** Live radar still shows ride areas, and Quick glance's layers are as they were

#### Scenario: Roads always shown
- **WHEN** the rider looks at the map's layers in Quick glance and in Live radar
- **THEN** neither view offers a Roads layer, and the base map's roads show in both

#### Scenario: Reasons for an area in Live radar
- **WHEN** at 08:20 the rider turns ride areas on in Live radar and selects the north area, where a thunderstorm is forecast for that hour
- **THEN** the north area's reasons for 8 AM are shown and name the thunderstorm

#### Scenario: Live radar while locked
- **WHEN** a rider without access opens the Radar tab
- **THEN** Live radar isn't offered and no rain tile is requested

### Requirement: Radar choices in Settings
Settings SHALL offer a Live radar section with two choices:
- **Radar default view:** Live radar or Quick glance. Live radar by default.
- **Time steps:** 15 min, 30 min or 1 hour, how far apart Live radar's stops over the last hour are. 15 min by default.

Changing the time step SHALL stop any playback and show Live radar's timeline on the newest frame with the new stops. These choices SHALL be kept with the rider's preferences on this device and survive relaunches and app updates. Preferences saved before these choices existed, or holding a value this version doesn't know, SHALL load with the defaults and with everything else unchanged.

#### Scenario: Radar choices in Settings
- **WHEN** a rider who hasn't changed them opens Settings
- **THEN** the Live radar section offers Radar default view, set to Live radar, and Time steps, set to 15 min, with 30 min and 1 hour also offered

#### Scenario: Radar choices from an older version
- **WHEN** preferences saved before the Radar choices existed are loaded
- **THEN** the default view is Live radar, the time step is 15 minutes, and every profile and other setting is unchanged

### Requirement: Where Live radar is available
Live radar SHALL be available only where one of its services has radar coverage at the evaluation location, within the 50 US states, Puerto Rico, the US Virgin Islands and Canada. Anywhere else, Live radar SHALL say that it isn't available there and that the ride areas still work, and SHALL request no tiles. The service SHALL be chosen for the evaluation location, not for wherever the rider pans the map. One service SHALL supply the whole map at a time.

#### Scenario: Live radar outside North America
- **WHEN** the evaluation location is London and the rider switches to Live radar
- **THEN** the screen says live radar isn't available there and that the ride areas still work, no rain tile is requested, and Quick glance still shows the areas' verdicts

#### Scenario: Live radar in Alaska
- **WHEN** the evaluation location is Anchorage and every rain service is working
- **THEN** the rain comes from NOAA MRMS and is credited to it

#### Scenario: Live radar in Canada
- **WHEN** the evaluation location is Toronto and every rain service is working
- **THEN** the rain comes from Environment and Climate Change Canada's GeoMet and is credited to it

### Requirement: Service order and silent fallback
For each evaluation location, the app SHALL try these services in order, skipping any that doesn't cover it:
1. The Iowa Environmental Mesonet's NEXRAD mosaic, for the contiguous US.
2. Environment and Climate Change Canada's MSC GeoMet.
3. NOAA's MRMS, through the National Weather Service's map services.

It SHALL use the first service whose newest frame was observed in the last 30 minutes. A service fails when it returns an error, times out, limits the app's requests, or has nothing observed in the last 30 minutes. The app SHALL then move to the next service without telling the rider or asking them to choose.

Before a request counts as failed, a request that times out, can't connect or gets a server error SHALL be asked once more. A failed service SHALL get no requests for 2 minutes, or until the retry time it gave if that's later, and then SHALL be tried first again. A service that limits the app's requests SHALL get none for 15 minutes, or until its retry time if that's later. When a service's tiles fail, the app SHALL move to the next service straight away instead of waiting for the next check. The first service in order SHALL take back over as soon as it delivers. Being offline SHALL NOT count as a service failure.

The rider SHALL NOT be able to see a list of services, or pick, order or switch one off; a service's name appears only in its credit. The map SHALL never show tiles from two services at the same time.

#### Scenario: Silent switch in Canada
- **WHEN** the evaluation location is Toronto, Environment Canada's GeoMet times out, and NOAA MRMS has a frame from 4 minutes ago
- **THEN** the map shows the MRMS frame with the MRMS credit, without an error message and without asking the rider anything

#### Scenario: Late frames in the US
- **WHEN** the evaluation location is Denver, the Iowa Environmental Mesonet's newest frame is 40 minutes old, Environment Canada's GeoMet fails, and NOAA MRMS has a frame from 4 minutes ago
- **THEN** the map shows the MRMS frame

#### Scenario: First rain service back
- **WHEN** the Iowa Environmental Mesonet failed at 08:00, NOAA MRMS took over, and at the first check after 08:02 the Mesonet delivers a fresh frame
- **THEN** the map shows the Mesonet's frame with its credit, and no more MRMS tiles are requested

#### Scenario: Failed rain service rests
- **WHEN** the Iowa Environmental Mesonet failed at 08:00 and the rider keeps Live radar open
- **THEN** no request goes to the Mesonet before 08:02, and from 08:02 it's tried first again

#### Scenario: One slow answer isn't a failure
- **WHEN** a request to the Iowa Environmental Mesonet times out once and its retry answers
- **THEN** the map shows the Mesonet's rain, and no service is marked as failing

#### Scenario: Rain service limiting the app
- **WHEN** the Iowa Environmental Mesonet answers at 08:00 that the app is making too many requests
- **THEN** that request isn't retried, the next service takes over, and no request goes to the Mesonet before 08:15

#### Scenario: Rain tiles failing
- **WHEN** the Iowa Environmental Mesonet lists a fresh frame but its tiles fail
- **THEN** the next service takes over straight away and its rain and credit are shown, without an error message

#### Scenario: Offline is not a rain service failure
- **WHEN** the device goes offline while Live radar is open and then reconnects
- **THEN** no service was marked as failing, and the first service in order is tried first

### Requirement: Observed rain over the last hour
Live radar's rain SHALL be observed precipitation only, never a forecast or an extrapolation. It SHALL open on the newest frame and state the time that frame was observed. Its timeline SHALL cover the last hour, from 60 minutes before the newest frame to the newest, in stops the rider's chosen time step apart (see "Radar choices in Settings"):
- every 15 minutes (the default): 5 stops, marked −60m, −45, −30, −15 and Latest
- every 30 minutes: 3 stops, marked −60m, −30 and Latest
- every hour: 2 stops, marked −60m and Latest

Each stop SHALL show the newest frame observed at or before it, and say when that frame was observed and how long ago.

The rider SHALL be able to move to any stop, and to play the stops as a loop from oldest to newest that pauses on the newest before repeating. Frames older than the newest SHALL be requested only for the chosen stops when the rider plays or moves back, or when storm paths need them. A longer step SHALL never request more frames than a shorter one. Live radar SHALL show only frames whose observation time it knows. Its timeline SHALL be separate from Quick glance's forecast hours. Switching to Live radar SHALL open it on the newest frame.

#### Scenario: Live radar opens on the newest frame
- **WHEN** it is 08:20, the newest frame was observed at 08:15, storm paths are off, and the rider opens Live radar
- **THEN** the map shows the 08:15 frame, the screen says it was observed at 8:15 AM, and no older frame is requested

#### Scenario: Playing the last hour
- **WHEN** the newest frame was observed at 08:15, the time step is 15 minutes, and the rider presses Play
- **THEN** the frames at or before 07:15, 07:30, 07:45, 08:00 and 08:15 are requested, and the map steps through those 5 stops and repeats

#### Scenario: Half-hour radar steps
- **WHEN** the rider chose 30-minute steps and the newest frame was observed at 08:15
- **THEN** the timeline has 3 stops, 07:15, 07:45 and 08:15, marked −60m, −30 and Latest

#### Scenario: Hourly radar steps
- **WHEN** the rider chose 1-hour steps, storm paths are off, the newest frame was observed at 08:15, and the rider presses Play
- **THEN** the timeline has 2 stops marked −60m and Latest, only the 07:15 and 08:15 frames are requested, and the map steps between them

#### Scenario: Moving back half an hour
- **WHEN** the newest frame was observed at 08:15, it is 08:20, and the rider moves the timeline to the stop 30 minutes back
- **THEN** the map shows the frame observed at or before 07:45, and the screen says it was observed at 7:45 AM, 35 minutes ago

#### Scenario: Switching views stops playback
- **WHEN** the rider is playing Live radar's loop and switches to Quick glance, then back
- **THEN** playback stopped, Quick glance shows its forecast hours, and Live radar opens on the newest frame

#### Scenario: Frame without a known time
- **WHEN** a rain service returns tiles but the app can't tell when they were observed
- **THEN** those tiles aren't shown, and that service counts as failing

### Requirement: Old and missing rain frames
When the newest frame Live radar can show is more than 30 minutes old, the screen SHALL say how old it is and that the rain may have moved. A frame more than 2 hours old SHALL NOT be shown. When no frame can be shown, Live radar SHALL say why, and that the ride areas still work. That happens when:
- every service covering the evaluation location is failing
- the device is offline with no recent frame cached
- the daily budget is spent with nothing recent cached

In that case Play and the timeline SHALL be unavailable, and no credit SHALL be shown. The app SHALL try again at the next check, which comes within 2½ minutes while every service is failing.

#### Scenario: Old rain frame
- **WHEN** the newest frame from every covering service is 45 minutes old
- **THEN** the map shows that frame, and the screen says "45 min old. Rain may have moved."

#### Scenario: Rain offline with a recent frame
- **WHEN** a frame observed at 08:15 is on the map and the device goes offline at 08:25
- **THEN** that frame stays, with its time, and from 08:46 the screen says how old it is

#### Scenario: Rain frame too old to show
- **WHEN** the device is offline and the newest cached frame was observed 2 hours 10 minutes ago
- **THEN** no rain is shown, the screen says it can't load the radar without a connection and that the ride areas still work, and Play and the timeline are unavailable

#### Scenario: Every rain service failing
- **WHEN** the evaluation location is Toronto, Live radar is open, and every covering service fails
- **THEN** no rain is shown, the screen says the radar isn't loading right now and that the ride areas still work, and the app tries again within 2½ minutes

### Requirement: Rain colors and key
Live radar SHALL draw rain on one scale of 8 bands, whatever service supplied it: 15–20, 20–30, 30–35, 35–40, 40–45, 45–50, 50–60 and 60+ dBZ. Rain rates from Environment Canada SHALL be converted to the same scale using Z = 200R^1.6. The bands SHALL group into four strengths:
- **Light:** 15–35 dBZ.
- **Moderate:** 35–45 dBZ.
- **Heavy:** 45–60 dBZ.
- **Extreme:** 60+ dBZ.

Live radar SHALL show a key with the scale, rain rates at the band edges in the rider's units, and what each strength means for a rider:
- Light: "Wet roads. Brake early and stay off the paint."
- Moderate: "Spray and a fogging visor. Slow down, lights on."
- Heavy: "Standing water and almost no visibility. Pull over."
- Extreme: "Hail is likely. Get under cover."

The key SHALL also explain storm paths as estimates.

#### Scenario: One scale for every service
- **WHEN** an Environment Canada pixel shows a rain rate of 40 mm/h (1.6 in/h), and an Iowa Environmental Mesonet pixel shows 48 dBZ
- **THEN** both are drawn in the 45–50 dBZ band, and both count as Heavy

#### Scenario: Rain key in the rider's units
- **WHEN** units are imperial
- **THEN** the key labels the band edges 0.03, 0.1, 0.5, 2 and 8+ in/h, at 20, 30, 40, 50 and 60 dBZ

#### Scenario: Rain key in metric
- **WHEN** units are metric
- **THEN** the key labels the band edges 0.6, 3, 12, 50 and 200+ mm/h

#### Scenario: What each strength means
- **WHEN** the rider reads Live radar's key
- **THEN** it says what Light, Moderate, Heavy and Extreme rain mean for a rider, and that storm paths are an estimate

### Requirement: Near you, in words
For the newest frame, Live radar SHALL say in words what rain is near the rider:
- In one line: the strength at the evaluation location, and the nearest storm cell with its strength, distance and direction, and which way it's moving when it's tracked.
- In a "Near you" list: up to three storm cells within the ride radius, nearest first. A local radius uses 10 mi (16 km). Each row gives the cell's strength, its distance and direction from the evaluation location, the name of the place it's over when known, and its movement and speed when tracked.

A storm cell is a connected area of at least moderate rain (35 dBZ). When there's no storm cell, the line SHALL name the nearest rain within the radius, or say there's no rain within it. Distances and speeds SHALL follow the rider's units. Selecting a cell in the list or on the map SHALL select it in both. When no frame can be shown, the line SHALL say why and the list SHALL be hidden.

#### Scenario: Rain near you
- **WHEN** there's light rain at the evaluation location and a heavy cell 13 mi (21 km) to the northwest, tracked moving east at 15 mph (24 km/h)
- **THEN** the line says "Light rain here. Heavy 13 mi NW, moving east.", and the first row says "Heavy rain · 13 mi NW" and "Moving east at 15 mph"

#### Scenario: Near you in metric
- **WHEN** units are metric and the same heavy cell is 21 km to the northwest, moving east at 24 km/h
- **THEN** the first row says "Heavy rain · 21 km NW" and "Moving east at 25 km/h"

#### Scenario: Dry near you
- **WHEN** the radius is 25 mi (40 km) and no rain is within it
- **THEN** the line says "No rain within 25 mi." and the list says there's no rain near you

#### Scenario: Only light rain nearby
- **WHEN** there's no storm cell within the radius, it's dry at the evaluation location, and the nearest light rain is 8 mi (13 km) to the south
- **THEN** the line says "No rain here. Light rain 8 mi S."

#### Scenario: Selecting a storm in Near you
- **WHEN** the rider selects the second row of Near you
- **THEN** that storm cell is selected on the map

#### Scenario: Near you without radar
- **WHEN** the device is offline with no recent frame
- **THEN** Near you is hidden

### Requirement: Storm paths, labelled as estimates
When storm paths are on, the map SHALL show, for each storm cell tracked across at least three frames spanning at least 10 minutes of the last hour, an estimate of where it could be over the next 30 minutes, going by how it has been moving, with a mark at 15 minutes. Storm paths SHALL be the only estimate on the Radar screen, and SHALL be labelled as an estimate wherever they're explained or read aloud.

No path SHALL be drawn for a cell that couldn't be tracked, or that moves slower than 3 mph (5 km/h). Storm paths SHALL use the observed frames of the last 30 minutes at least, requesting them under the same rules and budget as Live radar's frames. In Quick glance, turning storm paths on SHALL request those frames too, and SHALL draw the paths over the areas without drawing rain. A storm cell on the map SHALL be selectable, and its selection SHALL follow it from frame to frame.

#### Scenario: Storm path for a moving cell
- **WHEN** storm paths are on and a heavy cell has been tracked moving east at 15 mph (24 km/h) over the last 30 minutes
- **THEN** its path points east, ends about 7.5 mi (12 km) east of it at 30 minutes with a mark at 15 minutes, and is described as an estimate

#### Scenario: No path for a new cell
- **WHEN** storm paths are on and a cell appears only in the newest two frames
- **THEN** no path is drawn for it

#### Scenario: No path for a stationary cell
- **WHEN** storm paths are on and a tracked cell has moved less than 3 mph (5 km/h)
- **THEN** no path is drawn for it

#### Scenario: Storm paths off
- **WHEN** storm paths are off in Live radar and the rider hasn't played or moved back
- **THEN** no path is drawn and only the newest frame is requested

#### Scenario: Storm paths in Quick glance
- **WHEN** the rider turns storm paths on in Quick glance where a tracked heavy cell is moving east
- **THEN** its path is drawn over the areas, no rain is drawn, and the areas' verdicts are unchanged

### Requirement: Rain never changes a verdict
Neither observed rain nor storm paths SHALL change any verdict in the app. That includes each area's verdict and reasons, the timeline's Ride counts and the clear-directions line. Whatever Live radar is doing (fresh, old, failing or unavailable), the Ride, Maybe, Nah and Unknown areas, Quick glance's timeline, area reasons and refresh SHALL work as `ride-radar` specifies.

#### Scenario: Rain over a Ride area
- **WHEN** Live radar shows heavy rain over the northeast area, and the forecast makes the northeast area Ride for the current hour
- **THEN** the northeast area still shows Ride, with the same reasons as in Quick glance

#### Scenario: Areas work with every rain service down
- **WHEN** every rain service fails
- **THEN** Quick glance's areas, timeline, reasons and clear-directions line show what they show when the services work

### Requirement: Rain tiles only while on screen
The app SHALL request rain tiles only while the Radar tab is on screen and the app is in the foreground, and only in Live radar or with storm paths on. It SHALL NOT request them in the background, for widgets, the watch or notifications, or in advance. When the rider leaves the Radar tab, switches to Quick glance with storm paths off, or the app goes to the background, rain requests in flight SHALL be cancelled. While rain is on screen, the app SHALL check for a newer frame when Radar appears, and then no more often than every 5 minutes.

#### Scenario: Leaving the Radar tab
- **WHEN** Live radar is open and the rider switches from Radar to Today
- **THEN** no rain tile is requested until Radar is on screen again

#### Scenario: App in the background with Live radar open
- **WHEN** Live radar is open and the app goes to the background
- **THEN** rain requests in flight are cancelled, and none is made until Radar is on screen again

#### Scenario: Watching for newer frames
- **WHEN** the rider keeps Live radar open from 08:16 to 08:30
- **THEN** the app checks for a newer frame at most once in any 5 minutes, and shows each newer frame it finds

#### Scenario: Background refresh without rain
- **WHEN** a background refresh updates the forecasts
- **THEN** no rain tile is requested

### Requirement: Rain frames cached for their lifetime
A frame doesn't change once observed, so the app SHALL fetch each tile of a frame at most once. It SHALL reuse that tile whenever the frame is shown again, including after playing the loop again, zooming back in, switching tabs or relaunching. Cached rain tiles SHALL be deleted once their frame is more than 2 hours old. When the rider zooms in beyond the detail of the radar data, about 0.6 mi (1 km), the app SHALL enlarge the tiles it already has instead of requesting more detailed ones.

#### Scenario: Playing the loop again
- **WHEN** the rider plays the last hour twice with no newer frame published in between
- **THEN** the second loop requests no rain tile

#### Scenario: Back to Radar within a frame
- **WHEN** the rider views Live radar at 08:16, switches to Today, and returns to Radar at 08:18 with no newer frame published
- **THEN** the same frame shows again, and no rain tile is requested

#### Scenario: Zooming in past radar detail
- **WHEN** the rider zooms in beyond the radar data's detail
- **THEN** the rain is enlarged from tiles already loaded, and no more detailed tile is requested

#### Scenario: Old rain tiles deleted
- **WHEN** a cached frame becomes more than 2 hours old
- **THEN** its tiles are deleted from the device

### Requirement: Daily rain tile budget
Each device SHALL request at most 2,000 rain tiles per local calendar day, across all services. The budget SHALL be separate from `weather-data`'s forecast budget. Once the budget is spent:
- The app SHALL request no more rain tiles before local midnight.
- Live radar SHALL keep showing the frames it has, under the rules for old frames.
- The screen SHALL say "Paused until tomorrow. Daily radar limit reached."

#### Scenario: Rain budget spent
- **WHEN** the device has requested 2,000 rain tiles today and the rider pans to an area with no cached tiles
- **THEN** no rain tile is requested before midnight, and the screen says "Paused until tomorrow. Daily radar limit reached."

#### Scenario: Rain budget and forecasts
- **WHEN** the device has requested 2,000 rain tiles today
- **THEN** forecast refreshes still run under `weather-data`'s own budget

### Requirement: Rain source credit
While the map shows rain or storm paths, the Radar screen SHALL credit the service the frames came from, in text:
- Iowa Environmental Mesonet: "Radar: NOAA NEXRAD via the Iowa Environmental Mesonet, Iowa State University"
- Environment and Climate Change Canada: "Contains information licenced under the Data Server End-use Licence of Environment and Climate Change Canada.", with a link to that licence
- NOAA MRMS: "Radar: NOAA National Weather Service (MRMS)"

The credit SHALL change with the service in use. It SHALL use no provider logo and SHALL NOT suggest that a provider endorses the app. When no frame is shown, no rain credit SHALL be shown. The weather attribution that `ride-radar` requires SHALL stay as it is.

#### Scenario: Iowa Environmental Mesonet credit
- **WHEN** Live radar shows a frame from the Iowa Environmental Mesonet
- **THEN** the Radar screen shows "Radar: NOAA NEXRAD via the Iowa Environmental Mesonet, Iowa State University"

#### Scenario: Environment Canada credit
- **WHEN** Live radar shows a frame from Environment and Climate Change Canada's GeoMet
- **THEN** the Radar screen shows "Contains information licenced under the Data Server End-use Licence of Environment and Climate Change Canada." with a link to the licence

#### Scenario: Credit follows the rain service
- **WHEN** Live radar switches from the Iowa Environmental Mesonet to NOAA MRMS
- **THEN** the Mesonet's credit is replaced by "Radar: NOAA National Weather Service (MRMS)"

#### Scenario: No rain, no rain credit
- **WHEN** Quick glance is shown with storm paths off, or no frame can be shown
- **THEN** no rain credit is shown, and the weather attribution is still shown

### Requirement: Live radar read aloud
VoiceOver SHALL be able to read Live radar in words:
- the view and the answer line
- the timeline's stop, as the time observed and how long ago
- whether the frame is old, or why no rain is shown
- each storm cell's strength, distance, direction and movement, and whether its path is an estimate
- each Near you row
- the credit

#### Scenario: Live radar timeline read aloud
- **WHEN** it is 08:20, the newest frame was observed at 08:15, and VoiceOver focuses Live radar's timeline
- **THEN** VoiceOver reads 8:15 AM, 5 minutes ago, latest

#### Scenario: Storm cell read aloud
- **WHEN** VoiceOver focuses a heavy cell 13 mi (21 km) to the northwest moving east at 15 mph (24 km/h) with its path shown
- **THEN** VoiceOver reads heavy rain, 13 miles northwest, moving east at 15 miles per hour, and that the path is an estimate

#### Scenario: Unavailable radar read aloud
- **WHEN** the evaluation location is London, Live radar is shown, and VoiceOver focuses its message
- **THEN** VoiceOver reads that live radar isn't available here and the ride areas still work
