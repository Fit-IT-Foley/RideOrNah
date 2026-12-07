# Spec Delta

## ADDED Requirements

### Requirement: Playing through the hours
The radar's hour timeline SHALL offer Play, which moves the selected hour forward one hour at a time, and wraps from the last hour back to the first, until the rider pauses it. Every area and the clear-directions line SHALL follow each hour as it plays. Selecting an hour, pausing, switching views or leaving the Radar tab SHALL stop playback. Playing SHALL NOT make a forecast request. Play and Pause SHALL be operable and announced with VoiceOver.

#### Scenario: Playing the day
- **WHEN** it is 08:20 and the rider presses Play on the timeline
- **THEN** the selected hour moves to 9 AM, then 10 AM and on, each area shows its verdict for each hour, and no forecast request is made

#### Scenario: Play wraps to the first hour
- **WHEN** the timeline is playing and reaches its last hour
- **THEN** it continues from the first hour of the timeline

#### Scenario: Selecting an hour stops playback
- **WHEN** the timeline is playing and the rider selects 5 PM
- **THEN** playback stops on 5 PM
