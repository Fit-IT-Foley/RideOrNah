# Proposal

## Why

TestFlight feedback (27 Nov 2026) asked to "send calendar invites (via messages) to groups you have saved in the app". Riders often ride with the same people. Today a ride suggestion only reaches the rider's own calendar. They then have to retype the time and place into a group chat, which is the step that actually gets a group ride going.

## What Changes

- Riders can save named groups of people ("Sunday crew"), picking each member with the system contact picker. The app never asks for Contacts permission and stores only the name and the phone number or email the rider picked.
- Each ride suggestion gets an "Invite a group" action next to "Add to Calendar". It opens the system Messages composer, addressed to the group, with a short message (ride time, place and the forecast's call) and a calendar invite file attached that recipients can add to their own calendar.
- The rider reviews, edits and sends the message. The app never sends anything on its own and never learns more than whether the message was sent or cancelled.
- Groups sync through the rider's own iCloud, like preferences, when sync is on.
- This reverses the "inviting other people" non-goal of `calendar-suggestions`.
- Non-goals: tracking replies or RSVPs, group chats inside the app, invites by email, and sending invites for rides the app didn't suggest.

The same feedback batch also asked for weather.com and other free weather APIs, and for a radar screen. Both would add network destinations other than Apple services and are declined under the project's hard constraints. Neither WeatherKit nor MapKit offers radar imagery today.

## Capabilities

### New Capabilities
- `group-invites`: saving and editing rider groups, and inviting a group to a ride suggestion through the Messages composer with a calendar invite attached.

### Modified Capabilities
- None. The invite action sits beside the `ride-calendar` suggestions without changing their requirements.

## Impact

- App: a Groups screen in settings, a contact picker presenter, a Messages composer presenter, and an "Invite a group" action on suggestions. Builds on `ride-calendar` and `rider-preferences` (iCloud sync).
- Privacy: no new permissions. The contact picker and Messages composer run out of process. Group members' names, phone numbers and emails are stored on the device and in the rider's own iCloud key-value storage when sync is on. They leave the device only in a message the rider chooses to send through Apple's Messages app. Nothing is sent to us, so the privacy label stays "Data Not Collected".
- WeatherKit requests: none. Invites reuse the outlook's forecasts.
- Open question for the design session: where groups live in settings, and how the invite action sits next to "Add to Calendar".
