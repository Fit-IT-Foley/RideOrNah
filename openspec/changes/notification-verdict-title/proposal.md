# Proposal

## Why

A rider glancing at the morning notification should see the call before anything else. Today the notification has no title: iOS shows the app name, then a body that starts "Ride: clear 7–9 AM…", so the verdict reads as the first word of a sentence rather than an answer. Riders asked for the notification to plainly say whether to ride today.

## What Changes

- Each ride notification gets a title that is the day's call: "Ride today", "Maybe today" or "Nah today".
- The body keeps the detail (clear windows, or the main reason and clear directions, and the forecast age note) without repeating the verdict word.
- When the forecast is too old to call it, the title says "No call yet" and the body asks the rider to open the app, so no verdict is stated anywhere.
- The Alerts screen's notification preview shows the title above the body.
- Non-goals: changing when notifications fire, their days, or the verdict itself. Maybe stays a verdict; the engine's three answers are unchanged.

## Capabilities

### New Capabilities
- None.

### Modified Capabilities
- `ride-notifications`: Notification content and Honest forecast age now say where the verdict appears.

## Impact

- Changed: `Presentation/NotificationPlanner.swift`, `NotificationServices.swift`, `AlertsView.swift`, and their tests.
- Privacy: none. Notifications are still built and scheduled on the device.
- WeatherKit requests: none.
