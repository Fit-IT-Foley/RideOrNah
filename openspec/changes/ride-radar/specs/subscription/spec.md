# Spec Delta

## MODIFIED Requirements

### Requirement: What needs access
Verdicts, the 7-day outlook, day details, the radar, ride notifications, calendar suggestions, widget content and watch content SHALL require access. First-run setup, settings, profile and location editing, the paywall, restore, and the legal and about pages SHALL NOT require access.

#### Scenario: Editing without access
- **WHEN** a rider without access edits their limits
- **THEN** the edit is saved, and no verdict is shown

#### Scenario: Radar without access
- **WHEN** a rider without access opens the Radar tab
- **THEN** the tab says a subscription is needed and offers the plans, as Today and Week do, no area verdict is shown, and no weather request is made
