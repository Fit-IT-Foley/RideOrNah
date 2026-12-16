# Tasks

Every test that proves a scenario links to it with `// Scenario: <capability>: <scenario name>` on the line above it.

## 1. Wording

- [x] 1.1 Add `title` to `PlannedNotification` and build it in `NotificationPlanner`; drop the verdict prefix from the body. Verify tests linked to "Ride morning", "Maybe morning", "Nah morning", "Last night's forecast" and "Too old" pass.

## 2. Delivery and preview

- [x] 2.1 Pass the title through `NotificationCentering.add` into `UNMutableNotificationContent.title`, and record it in the stub. Verify the coordinator tests linked to "Settings change" and "Refresh runs in time" check the title.
- [x] 2.2 Show the title above the body in the Alerts screen preview. Verify the Alerts UI test still finds the preview.

## 3. Coverage

- [x] 3.1 `make spec-coverage CHANGE=notification-verdict-title` passes.
