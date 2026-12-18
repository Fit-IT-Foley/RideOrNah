## MODIFIED Requirements

### Requirement: Same verdict as the app
Widgets SHALL evaluate the active profile at the background location source, with the active profile's radius, using the same rules as the app. Given the same forecast and settings, a widget SHALL NEVER show a different verdict from the app.

#### Scenario: Matching verdicts
- **WHEN** the app shows Maybe for the background location source
- **THEN** the widget also shows Maybe
