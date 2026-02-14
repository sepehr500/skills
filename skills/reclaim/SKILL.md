---
name: reclaim
description: Interact with Reclaim.ai calendar intelligence API to manage smart meetings, habits, tasks, and scheduling.
---

# Reclaim AI Skill

Interact with Reclaim.ai calendar intelligence API to manage smart meetings, habits, tasks, and scheduling.

## Setup

Requires `RECLAIM_TOKEN` environment variable set with your Reclaim API key (get it from https://app.reclaim.ai/settings/developer).

**Get your calendarId** (needed for creating meetings):

```bash
./reclaim.sh me
```

Note the `CalID` value in the output — use it as `calendarId` in JSON templates below.

## Usage

Use the `reclaim.sh` helper script to interact with the API:

```bash
./reclaim.sh smart-meetings                    # List all smart meetings
./reclaim.sh smart-meeting <lineageId>         # Get specific smart meeting
./reclaim.sh create-smart-meeting <json>        # Create from JSON file or string
./reclaim.sh patch-meeting <lineageId> <json>   # Update meeting (PATCH) from JSON file or string
./reclaim.sh enable-meeting <lineageId>         # Enable a disabled meeting
./reclaim.sh disable-meeting <lineageId>        # Disable a meeting
./reclaim.sh delete-smart-meeting <lineageId>   # Delete a smart meeting
./reclaim.sh smart-habits                      # List all smart habits
./reclaim.sh tasks                             # List all tasks
./reclaim.sh events [start] [end]              # List events (default: today)
./reclaim.sh me                                # Current user info
./reclaim.sh raw <endpoint> [method]           # Raw API call
```

## Creating Smart Meetings

Use `create-smart-meeting` with a JSON payload. Write the JSON to a temp file and pass the path.

### Gotchas

- The `type` and `calendarId` fields are **required in practice** even though the swagger schema doesn't list them as required. Without them the API returns an empty 400.
- Get your `calendarId` by running `./reclaim.sh me` and using the `CalID` value.
- Use `?sendUpdates=true` query param (already included in the script) to notify attendees.

### 1:1 Meeting Template (Weekly)

```json
{
  "title": "Alice/Bob 1x1",
  "enabled": true,
  "type": "MEETING",
  "calendarId": YOUR_CALENDAR_ID,
  "eventType": "ONE_ON_ONE",
  "durationMinMins": 30,
  "durationMaxMins": 30,
  "idealTime": "14:00:00",
  "defenseAggression": "DEFAULT",
  "visibility": "DEFAULT",
  "autoDecline": false,
  "location": "",
  "reservedWords": [],
  "starting": "2026-02-16",
  "recurrence": {
    "frequency": "WEEKLY",
    "interval": 1,
    "idealDays": ["MONDAY"]
  },
  "organizer": {
    "timePolicyType": "MEETING",
    "priority": "P2"
  },
  "attendees": [
    {
      "email": "attendee@example.com",
      "required": true,
      "timePolicyType": "MEETING",
      "priority": "P1"
    }
  ]
}
```

### Key fields to customize per meeting

| Field | Description | Common values |
|-------|-------------|---------------|
| `title` | Meeting title | `"Alice/Bob 1x1"` |
| `eventType` | Meeting category | `ONE_ON_ONE`, `TEAM_MEETING`, `EXTERNAL_MEETING` |
| `durationMinMins` / `durationMaxMins` | Duration in minutes | `15`, `30`, `60` |
| `idealTime` | Preferred time (HH:MM:SS) | `"14:00:00"` |
| `starting` | First possible date (YYYY-MM-DD) | Next occurrence of ideal day |
| `recurrence.frequency` | How often | `WEEKLY`, `MONTHLY` |
| `recurrence.interval` | Every N periods | `1` = every week, `2` = biweekly |
| `recurrence.idealDays` | Preferred days (weekly) | `["MONDAY"]`, `["TUESDAY", "FRIDAY"]` |
| `recurrence.idealMonthlyDay` | Preferred day (monthly) | `{"idealDayOfWeek": "WEDNESDAY", "idealWeek": 3}` |
| `defenseAggression` | How aggressively to protect time | `NONE`, `LOW`, `DEFAULT`, `HIGH`, `MAX` |
| `attendees[].priority` | Attendee priority | `P1` (high) to `P4` (low) |

### Example: Create biweekly 1:1

```json
{
  "title": "Alice/Bob 1:1",
  "enabled": true,
  "type": "MEETING",
  "calendarId": YOUR_CALENDAR_ID,
  "eventType": "ONE_ON_ONE",
  "durationMinMins": 15,
  "durationMaxMins": 15,
  "idealTime": "13:00:00",
  "defenseAggression": "DEFAULT",
  "visibility": "DEFAULT",
  "autoDecline": false,
  "location": "",
  "reservedWords": [],
  "starting": "2026-02-17",
  "recurrence": {
    "frequency": "WEEKLY",
    "interval": 2,
    "idealDays": ["TUESDAY"]
  },
  "organizer": { "timePolicyType": "MEETING", "priority": "P2" },
  "attendees": [{ "email": "attendee@example.com", "required": true, "timePolicyType": "MEETING", "priority": "P1" }]
}
```

### Example: Monthly team meeting

```json
{
  "title": "Monthly Sync",
  "enabled": true,
  "type": "MEETING",
  "calendarId": YOUR_CALENDAR_ID,
  "eventType": "TEAM_MEETING",
  "durationMinMins": 60,
  "durationMaxMins": 60,
  "idealTime": "14:00:00",
  "defenseAggression": "DEFAULT",
  "visibility": "DEFAULT",
  "autoDecline": false,
  "location": "",
  "reservedWords": [],
  "starting": "2026-03-01",
  "recurrence": {
    "frequency": "MONTHLY",
    "interval": 1,
    "idealMonthlyDay": { "idealDayOfWeek": "WEDNESDAY", "idealWeek": 1 }
  },
  "organizer": { "timePolicyType": "MEETING", "priority": "P2" },
  "attendees": [
    { "email": "attendee1@example.com", "required": true, "timePolicyType": "MEETING", "priority": "P1" },
    { "email": "attendee2@example.com", "required": true, "timePolicyType": "MEETING", "priority": "P1" }
  ]
}
```

## API Reference

- Base URL: `https://api.app.reclaim.ai`
- Auth: `Authorization: Bearer $RECLAIM_TOKEN`
- Swagger: https://api.app.reclaim.ai/swagger/reclaim-api-0.1.yml
- The API occasionally returns transient 401s; retry once if that happens.

### Key Endpoints

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/api/users/current` | GET | Current user info |
| `/api/smart-meetings` | GET | List all smart meetings |
| `/api/smart-meetings?sendUpdates=true` | POST | Create smart meeting |
| `/api/smart-meetings/{lineageId}` | GET/PATCH/DELETE | CRUD smart meeting (use PATCH not PUT) |
| `/api/smart-meetings/{lineageId}/enable` | POST | Enable a disabled meeting |
| `/api/smart-meetings/{lineageId}/disable` | POST | Disable a meeting |
| `/api/smart-habits` | GET/POST | List/create smart habits |
| `/api/smart-habits/{lineageId}` | GET/PUT/DELETE | CRUD smart habit |
| `/api/tasks` | GET/POST | List/create tasks |
| `/api/tasks/{id}` | GET/PUT/DELETE | CRUD task |
| `/api/events` | GET | List events (params: start, end, sourceDetails) |
| `/api/calendars/primary` | GET | Primary calendar info |
| `/api/moment` | GET | Current moment/context |

### Smart Meeting Statuses

| Status | Meaning |
|--------|---------|
| `ACTIVE` | Reclaim is actively scheduling this meeting |
| `DISABLED` | Meeting exists but is not being scheduled |
| `ACTIVE_TIME_POLICY_EMPTY` | Active but no valid time windows (needs attention) |
