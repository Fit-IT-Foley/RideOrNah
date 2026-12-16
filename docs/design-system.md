# Design system

The source is the "Ride or Nah" page of the design canvas: https://claude.ai/artifact/ErZgTar5mNffaSuyjv57q2 (boards Today — Nah, Today — Ride, Next 7 days, Day detail, Notification settings, Daily notifications, and in the "Radar — where and when to ride" row: Radar — today, Radar map — 100 mi (17 areas) and Local, Radar — missing data, and tomorrow). The canvas's "Vespa or No Thank You" page is a separate design and never feeds this app. Share and Messages boards are marked "not in spec yet" and aren't built.

Tokens live in `RideOrNah/DesignSystem/Theme.swift`. Screens use them and never hard-code colors or fonts.

## Look

The app is dark only. The design is built on a near-black ground, so the app sets `preferredColorScheme(.dark)`. `app-platform`'s appearance requirement says so, and a change to the system light/dark setting leaves the app as it is.

| Token | Value | Use |
|---|---|---|
| `ground` | `#0A0B0D` | Screen background |
| `ink` | `#F2F1EE` | Primary text |
| `inkSecondary` | `#C9CCD2` | Secondary text, section labels |
| `inkTertiary` | `#9A9EA6` | Captions, timestamps |
| `inkQuiet` | `#8A8E96` | Inactive tabs, chevrons |
| `accent` | `#FF6B1A` | Ride, actions, active tab, emphasis |
| `nah` | `#BFD8EE` | Nah, hard breaches |
| `nahInk` | `#E8EEF5` | The big NAH word |
| `reasonWarm` | `#FFE2C7` | The italic reason line on Maybe and Ride |
| `card` | white at 5% with a 9% white hairline | Cards (26 pt radius) |
| `rule` | white at 8–10% | Dividers |

Verdicts are never color alone. Every verdict appears as its word, and every pill has a text label.

- **Ride:** filled accent pill, black text.
- **Maybe:** accent outline pill, ink text.
- **Nah:** filled `nah` pill, black text.
- **Unknown:** dashed white outline, "CAN'T TELL" in quiet text.

## Type

The canvas uses Barlow Condensed (display), Barlow (body) and Cormorant Garamond italic (the reason line), all Google Fonts. The app uses the system's closest equivalents, so no font files are downloaded or bundled:

| Role | Canvas | App |
|---|---|---|
| Verdict word | Barlow Condensed 800, 120–180 pt, tight | SF Pro, `.width(.compressed)`, black, uppercase, scaled to fit |
| Headings, pills, labels | Barlow Condensed 600–800, uppercase, tracked | SF Pro `.width(.condensed)`, bold, uppercase, tracking 1–3 |
| Body | Barlow 400–600 | SF Pro (system) |
| Reason line | Cormorant Garamond italic 600 | New York (`.serif`) italic, semibold |

Everything uses Dynamic Type text styles scaled from these sizes, so the largest accessibility size still fits by scrolling.

## Components

- **Wordmark:** "RIDE *or* NAH", condensed caps with an italic serif "or" in accent.
- **App icon:** option E on the canvas's "App icon — wordmark with gauge" board: the stacked wordmark inside tachometer ticks, orange on the Ride side, blue on the Nah side, with a white needle on Ride. `make app-icon` redraws it from `scripts/render-app-icon.swift` into both apps' asset catalogs.
- **Riding line:** profile, location and radius on Today and Radar, as icon labels in secondary ink with no action. They change only in Settings (TestFlight feedback, 16 Dec).
- **Verdict pill:** see above, 26 pt tall.
- **Severity tag:** "HARD" is filled `nah`, "SOFT" is a white outline.
- **Card:** a 26 pt radius `card`, holding a section label (condensed caps, tracked).
- **Primary button:** an accent capsule, 44 pt or taller, black text. Secondary is an outline capsule.
- **Tab bar:** Today, Week, Radar, Alerts, with stroke icons. Radar uses the `scope` SF Symbol, the closest to the canvas's ring-and-sweep icon; the riding line's radius shares it, since both are about the ride radius.
- **Attribution footer:** the Apple Weather mark plus "Weather data sources", on every weather screen.

## Radar

The Radar boards draw the ride radius on a dark Apple Maps map, split into one area per forecast point, with an hour timeline under it.

- **Areas:** `Theme.areaFill`, `areaEdge` and `areaEdgeStyle`. Ride is accent at 34% with an accent edge. Nah is `nah` at 30%. Unknown has no fill and a dashed white edge. Maybe is the one change from the canvas: map overlays take a plain fill, so it's a light accent fill (12%) with a 1.5 pt accent edge instead of hatching. Its pill says MAYBE, so color is never the only signal. The selected area has a 2.5 pt `ink` outline.
- **Area buttons:** a compact verdict pill (`VerdictPill(compact: true)`, 18 pt, on a dark backing) under the direction (HERE, N, NE…). The direction hides when the ring is under 110 pt on screen, so labels don't crowd when zoomed out. Each button reads as its area, the hour, the verdict and its reasons.
- **Hour strip:** one bar per hour, 6 pt tall plus up to 34 pt for its share of Ride areas, the selected bar at full strength and the rest at 42%. Accent ticks mark ride-window hours, `Theme.darkHours` shades before sunrise and after sunset from the exact minute, and a 28 pt `ink` thumb with an accent ring sits on the selected hour. VoiceOver hears it as a slider that says each hour, its notes and its Ride count.
- **Clear line:** the hour as a section label, then "Clear to the …" in condensed bold with the directions in accent.

### Quick glance and Live radar

The board "Radar — Quick glance, Live radar, Velocity" (5 Dec) adds a view switch over the map. Velocity is a separate change and isn't built yet.

- **View switch:** a segmented control, Quick glance | Live radar, under the riding line. Radar opens on the view last used.
- **Map:** full width and 600 pt tall, zooming with a pinch only so a one-finger swipe scrolls the screen. The areas, rain, ring and storm paths are drawn on a canvas over the muted Apple Maps base. "Roads" off lays a ground scrim at 62% over the base map.
- **Layer chips:** glass capsules along the map's top with a check box: Storm paths and Roads in Quick glance, plus Ride areas in Live radar. Each view keeps its own. The amber `Theme.stale` chip under them says when the radar is old or paused.
- **Time panel:** a glass panel inside the map's bottom edge, with Play/Pause (44 pt), the big time, a note and a summary, then the view's strip. Quick glance uses the hour strip without its legend, which moves to the key card. Live radar uses `FrameScrubber`: 13 stops from −60m to Latest, each bar in the color of that frame's strongest rain.
- **Rain colors:** `Theme.rainBands`, eight NWS-style bands from 15 to 60+ dBZ (#2D7FC1, #25B24A, #127A32, #F2DE1B, #F59A1F, #E2311D, #A3101C, #D23FE0), drawn at 88%. Every service is decoded onto these bands.
- **Storm paths:** a white cone at 10% with a 1.3 pt ink edge, a dot at the cell and a mark at 15 minutes. A selected cell gets a dashed ink ring. Cells are 48 pt targets.
- **Map marks:** a pulsing YOU marker when ride areas are off, a north arrow, and a 10 mi (10 km) scale bar.
- **Cards:** Quick glance shows its key, then the area's reasons. Live radar shows the rain key (scale, rates at the band edges in the rider's units, what each strength means, storm paths), then Near you, then the service's credit and the Apple Weather mark. Without radar, a glass card sits in the middle of the map, Play and the strip are disabled, and Near you hides.

Screens the canvas doesn't draw (first-run setup, settings, profiles, locations, paywall, widgets, watch) use the same tokens and components.
