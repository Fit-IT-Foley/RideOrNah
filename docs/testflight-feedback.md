# TestFlight feedback

Every piece of feedback sent from TestFlight for Ride or Nah, and what became of it. Feedback is read from App Store Connect (read-only, app `6839842579`). An item is new when it isn't in this table.

Outcomes:
- **Shipped:** built and merged.
- **Fix in review / Proposed:** a pull request is open.
- **Covered:** another change already does it.
- **Declined:** conflicts with the hard constraints in `openspec/config.yaml`.
- **Owner decision:** a product call that waits on the owner before anything is built.

All items so far came from an iPhone17_1 on iOS 27.2.1.

| Date | Feedback | Outcome | Change / PR |
|---|---|---|---|
| 2026-11-27 | "you should be able to check or uncheck these boxes so people who don't care about any factor can uncheck them" | Shipped: factors can be switched off during setup. | `rider-preferences`, [#25](https://github.com/Fit-IT-Foley/RideOrNah/pull/25) |
| 2026-11-27 | "make a radar app screen" | Shipped: the Radar tab, then Live radar from three free radar services the owner chose on 3 Dec. | `ride-radar` [#30](https://github.com/Fit-IT-Foley/RideOrNah/pull/30), `live-rain-layer` [#35](https://github.com/Fit-IT-Foley/RideOrNah/pull/35) |
| 2026-11-27 | "this should take APIS from weather.com and other free API weather sites. it shouldd also have a radar page" | Radar page: shipped, as above. Forecasts from weather.com and other free weather APIs: not built; WeatherKit stays the forecast source. | [#30](https://github.com/Fit-IT-Foley/RideOrNah/pull/30), [#35](https://github.com/Fit-IT-Foley/RideOrNah/pull/35) |
| 2026-11-27 | "you should be able to send calendar invites (via messages) to groups you have saved in the app" | Proposed as `group-ride-invites`. Design session pending. | [#29](https://github.com/Fit-IT-Foley/RideOrNah/pull/29) |
| 2026-12-05 | "incorporate the sliding time bar into the map itself … put the ride maybe not and can't tell icons at the top embedded inside the map and put the sliding time bar at the bottom of the map" | Mostly shipped: the time bar now sits in a panel at the bottom of a taller map, with Play. The Ride / Maybe / Nah key still sits below the map rather than inside it. | `live-rain-layer`, [#35](https://github.com/Fit-IT-Foley/RideOrNah/pull/35) |
| 2026-12-05 | "add all the time meaning 24/7" (on the "How do you ride?" setup screen) | Owner decision: add a fourth riding style that judges every hour of every day, darkness included, and what to call it. | — |
| 2026-12-09 | "for the "time" box. You should be able to adjust if you do it by hourly or 15 minutes … adjust the timing increments" (Live radar) | Owner decision: Live radar already steps every 5 minutes over the last hour, and Quick glance is hourly because WeatherKit forecasts are hourly. Which view and which steps are wanted needs clarifying. | — |
| 2026-12-09 | "you should also be able to adjust the look ahead feature so if I wanna look ahead 12 hours or 24 hours, I can do that with live rader" | Owner decision: Live radar shows observed rain only. Looking ahead means forecast rain imagery, a new data source and a new feature. | — |
| 2026-12-09 | "The default view for the screen should be live radar instead of quick view. You should be able to set this default value in settings." | Owner decision: it reverses the 5 Dec choice (open on Quick glance the first time, then the last view used). | — |
| 2026-12-09 | ""roads" shouldn't be something you can check and uncheck… please remove this" | Fix in review: the Roads layer is gone and the base map's roads always show. | `live-rain-layer`, [#39](https://github.com/Fit-IT-Foley/RideOrNah/pull/39) |
| 2026-12-09 | "if I click on a certain section of the map like clicking nah or clicking, maybe I should be able to see a reason why" (Live radar) | Fix in review: with ride areas on, selecting an area in Live radar shows its reasons, as Quick glance does. | `live-rain-layer`, [#39](https://github.com/Fit-IT-Foley/RideOrNah/pull/39) |
| 2026-12-09 | "I also want my notifications to tell me ride maybe or not when the notification tab pops up … then it'll just say click for more information" | Covered: the notification title becomes "Ride today", "Maybe today" or "Nah today". Tapping a notification already opens Today. | `notification-verdict-title`, [#28](https://github.com/Fit-IT-Foley/RideOrNah/pull/28) |
| 2026-12-09 | "add a feature to see where I live and where I work and then tell me whether or not I can ride to work and ride home … what time I get off work and what time I go to work and what days I work on" | Proposed as `commute-check` (proposal and specs). Design session pending. | [#38](https://github.com/Fit-IT-Foley/RideOrNah/pull/38) |
| 2026-12-09 | "The right suggestions should just be attached to the calendar that's on your iPhone and you can decide which one … decide which areas I want to add to my ride to the calendar …" | Owner decision: adding suggestions straight to a chosen calendar, or reading calendar entries for where the rider rides, needs full calendar access and breaks the "we never read your calendar" promise. Today the system editor lets the rider pick the calendar. The commute part is in `commute-check`. | — |
| 2026-12-09 | "I don't want my bike my Current Location in my range to be a drop-down here. I want those to exclusively live in the settings screen" (Today) | Owner decision: removes the profile, place and today-only radius pickers from Today, including the today-only radius override in `rider-preferences`. | — |
| 2026-12-09 | "I want to be able to decide what time I get the notification every morning … click notifications then navigate to schedule" (Settings) | Owner decision: the time and days are already set on the Alerts tab. Whether Settings should also link to them is a navigation call. | — |
