# Proposal

## Why

TestFlight feedback on the "How do you ride?" setup screen: "add all the time meaning 24/7". The three riding styles all leave hours unjudged. Commute and Weekends judge only their windows, and Anytime judges sunrise to sunset. A rider who rides at any hour, night included, has no style that fits, and after sunset Anytime says there's no daylight left. The owner decided (16 Dec): add a fourth style, "24/7", that judges every hour of every day, darkness included.

## What Changes

- Setup's "How do you ride?" offers a fourth style, "24/7": every hour of every day, darkness included.
- 24/7 is a ride window from midnight to midnight on every day of the week. Ride windows can now end at midnight (24:00).
- The engine judges a midnight-to-midnight window like any window. Today it judges only the hours left until midnight, so a 24/7 day never reports "no daylight remaining" or "no ride windows remaining".
- Today on a 24/7 day shows "Today's call" all day and night, with "Clear until midnight" for Ride and one ride window labelled "All day". It shows no "Tonight's call", because today's call already covers the night.
- The week, day detail, notification, widgets and watch say "All day" or "Clear around the clock" instead of a "12–12 AM" range.
- The profile editor gets an "All day" switch on each ride window, so riders can set it up later too.
- Not changed: ride opportunities and suggestions stay in daylight. The radar is unchanged.

## Capabilities

### New Capabilities
- None.

### Modified Capabilities
- `ride-verdict`: ride windows can run midnight to midnight, judged from the current hour today.
- `verdict-display`: Today, the week and the day detail for days ridden around the clock.
- `ride-notifications`: the notification says "clear all day" for a 24/7 day.
- `rider-profiles` (in the unarchived `rider-preferences` change): the 24/7 preset and all-day windows.

## Impact

- Code: `RidingStyle.allTheTime`, `RideWindow.allDay` and `isAllDay`, the engine's window interval and today's hours, `DisplayFormatter.windowRange`, `TodayPresenter`, `OutlookPresenter`, `DayDetailPresenter`, `WatchPresenter`, `FirstRunView` and `WindowEditor`.
- Stored data: none changes shape. A 24/7 profile is an ordinary profile with one window, so existing profiles decode as before.
- WeatherKit requests: none added. The app already fetches every hour through the end of the sixth day.
- Privacy: none.
