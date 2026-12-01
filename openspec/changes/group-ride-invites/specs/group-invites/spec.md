# Spec Delta

## Purpose

Lets riders save groups of people they ride with and invite a group to a ride suggestion through Messages, with a calendar invite attached, without the app reading contacts or sending anything on its own.

## ADDED Requirements

### Requirement: Saved groups
The rider SHALL be able to create, rename and delete named groups, and add or remove members. Members SHALL be chosen with the system contact picker, one phone number or email per member. The system SHALL NOT request Contacts permission, and SHALL store only each member's display name and the phone number or email the rider picked. A group SHALL hold at most 20 members, and the rider SHALL be able to save at most 10 groups.

#### Scenario: Creating a group
- **WHEN** the rider creates a group named "Sunday crew" and picks two contacts' phone numbers
- **THEN** the group is saved with those two members, and no Contacts permission prompt has appeared

#### Scenario: Group full
- **WHEN** a group already has 20 members
- **THEN** the add member action is unavailable for it, with a note that groups hold up to 20 people

#### Scenario: Deleting a group
- **WHEN** the rider deletes "Sunday crew"
- **THEN** the group and its members are removed from the device and, when sync is on, from the rider's iCloud

### Requirement: Groups sync with preferences
Groups SHALL follow the rider's iCloud sync setting from `rider-profiles`: synced through the rider's own iCloud key-value storage when sync is on, kept on the device only when it's off.

#### Scenario: Groups on a new iPhone
- **WHEN** sync is on and the rider sets up a new iPhone signed in to the same iCloud account
- **THEN** their saved groups appear without being re-entered

### Requirement: Inviting a group to a ride
While ride suggestions are on and the rider has at least one group, each ride suggestion SHALL offer "Invite a group". Choosing a group SHALL open the system Messages composer addressed to its members, pre-filled with a message naming the ride's day, time range and place, the day's verdict word, and when the forecast was fetched, and with a calendar invite file attached for the same time and place. The rider SHALL be able to edit, send or cancel. The system SHALL NEVER send a message without the rider sending it from the composer.

#### Scenario: Inviting Sunday crew
- **WHEN** the rider chooses "Invite a group" on Saturday's 11 AM–5:30 PM suggestion and picks "Sunday crew"
- **THEN** the Messages composer opens addressed to both members, with a message naming Saturday, 11 AM–5:30 PM, the place, and "Ride", and a calendar invite for that time attached

#### Scenario: Cancelling an invite
- **WHEN** the rider cancels the Messages composer
- **THEN** nothing is sent, and the suggestion stays as it was

#### Scenario: No groups yet
- **WHEN** the rider has no saved groups
- **THEN** suggestions show no "Invite a group" action, and settings offer to create a group

### Requirement: Invites only from a fresh forecast
The "Invite a group" action SHALL follow the suggestion rules in `ride-calendar`: it SHALL NOT be offered while the forecast is more than 3 hours old, or on days whose verdict is Unknown. When the device can't send messages, the action SHALL NOT be offered.

#### Scenario: Stale forecast, no invite
- **WHEN** the forecast is more than 3 hours old
- **THEN** no suggestion offers "Invite a group" until the forecast refreshes

#### Scenario: Device can't send messages
- **WHEN** the device has Messages unavailable
- **THEN** no suggestion offers "Invite a group"
