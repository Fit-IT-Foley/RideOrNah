# Design

## Context

`NotificationPlanner` (RideOrNahKit, `Presentation`) builds each `PlannedNotification` with a single `body`. `NotificationScheduler` hands it to `UNMutableNotificationContent.body`; no title is set.

## Decisions

- **Add `title` to `PlannedNotification`.** The planner owns all notification wording, so the title is built there next to the body and is testable with `swift test`. Words: "Ride today", "Maybe today", "Nah today"; "No call yet" when the forecast is too old or missing. Notifications fire on the morning of the day they describe, so "today" is always true.
- **Body drops the "Ride:" / "Maybe:" / "Nah:" prefix** and starts with a capital: "Clear 7–9 AM and 4–6 PM.", "Gusts up to 34 mph to the west, 4–6 PM. Clear to the south." Repeating the word would push the detail off the collapsed Lock Screen line.
- **`NotificationCentering.add` takes a `title`.** The stub records it so app-hosted tests can check what iOS would show.

## Risks

- Notifications scheduled by the previous build have no title until the next rebuild, which happens on the next fetch or launch. Acceptable.
