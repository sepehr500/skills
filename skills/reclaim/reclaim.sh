#!/usr/bin/env bash
set -euo pipefail

BASE_URL="https://api.app.reclaim.ai"
TOKEN="${RECLAIM_TOKEN:?Set RECLAIM_TOKEN env var (get from https://app.reclaim.ai/settings/developer)}"

api() {
  local method="${1:-GET}"
  local endpoint="$2"
  shift 2
  curl -s -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
    -X "$method" "${BASE_URL}${endpoint}" "$@"
}

# api call with retry on transient 401s
api_retry() {
  local method="$1" endpoint="$2"
  shift 2
  local tmpfile
  tmpfile=$(mktemp)
  local http_code
  for attempt in 1 2 3; do
    http_code=$(curl -s -o "$tmpfile" -w "%{http_code}" -H "Authorization: Bearer $TOKEN" \
      -H "Content-Type: application/json" -X "$method" "${BASE_URL}${endpoint}" "$@")
    if [ "$http_code" != "401" ]; then break; fi
    sleep 1
  done
  cat "$tmpfile"
  rm -f "$tmpfile"
  if [ "$http_code" -ge 200 ] 2>/dev/null && [ "$http_code" -lt 300 ] 2>/dev/null; then
    return 0
  fi
  return 1
}

# Resolve calendarId from the API (cached per invocation)
get_calendar_id() {
  api GET /api/calendars/primary | python3 -c "import sys,json; print(json.load(sys.stdin)['id'])"
}

cmd="${1:-help}"
shift || true

case "$cmd" in
  me)
    api GET /api/users/current | python3 -c "
import sys, json
u = json.load(sys.stdin)
print(f\"Name:     {u['name']}\")
print(f\"Email:    {u['email']}\")
print(f\"Edition:  {u['edition']}\")
print(f\"Timezone: {u['timezone']['id']}\")
print(f\"Calendar: {u.get('primaryCalendar', {}).get('calendarId', 'N/A')}\")
print(f\"CalID:    {u.get('primaryCalendar', {}).get('id', 'N/A')}\")
"
    ;;

  smart-meetings)
    api GET /api/smart-meetings | python3 -c "
import sys, json
data = json.load(sys.stdin)
active = [m for m in data if m['status'] == 'ACTIVE']
disabled = [m for m in data if m['status'] != 'ACTIVE']

def fmt(m):
    s = m['activeSeries']
    title = s.get('title', '?')
    lid = m['lineageId']
    freq = s.get('recurrence', {}).get('frequency', '?')
    interval = s.get('recurrence', {}).get('interval', 1)
    days = s.get('recurrence', {}).get('idealDays', [])
    dur_min = s.get('durationMinMins', '?')
    dur_max = s.get('durationMaxMins', '?')
    dur = f'{dur_min}min' if dur_min == dur_max else f'{dur_min}-{dur_max}min'
    ideal = s.get('idealTime', '?')
    etype = s.get('eventType', '?')
    atts = [a['attendee'].get('name') or a['attendee'].get('email', '?') for a in s.get('attendees', [])]
    sched = f'every {interval} week(s)' if freq == 'WEEKLY' else f'monthly'
    if days:
        sched += f' on {', '.join(d.title() for d in days)}'
    print(f'  {title}')
    print(f'    ID: {lid} | {dur} | {sched} | ideal: {ideal}')
    print(f'    Type: {etype} | Attendees: {', '.join(atts)}')
    print()

print(f'=== Active Smart Meetings ({len(active)}) ===')
print()
for m in sorted(active, key=lambda x: x['activeSeries'].get('title', '')):
    fmt(m)

if disabled:
    print(f'=== Disabled/Other ({len(disabled)}) ===')
    print()
    for m in sorted(disabled, key=lambda x: x['activeSeries'].get('title', '')):
        fmt(m)
"
    ;;

  smart-meeting)
    lid="${1:?Usage: reclaim.sh smart-meeting <lineageId>}"
    api GET "/api/smart-meetings/$lid" | python3 -m json.tool
    ;;

  create-smart-meeting)
    # Usage: reclaim.sh create-smart-meeting <json-file-or-string>
    json_input="${1:?Usage: reclaim.sh create-smart-meeting <json-file-or-string>}"
    if [ -f "$json_input" ]; then
      payload=$(cat "$json_input")
    else
      payload="$json_input"
    fi
    api POST "/api/smart-meetings?sendUpdates=true" -d "$payload" | python3 -c "
import sys, json
data = json.load(sys.stdin)
if 'lineageId' in data:
    s = data.get('activeSeries', {})
    atts = [a['attendee'].get('name') or a['attendee'].get('email', '?') for a in s.get('attendees', [])]
    days = s.get('recurrence', {}).get('idealDays', [])
    interval = s.get('recurrence', {}).get('interval', 1)
    freq = s.get('recurrence', {}).get('frequency', '?')
    sched = f'every {interval} week(s)' if freq == 'WEEKLY' else 'monthly'
    if days:
        sched += f' on {chr(44).join(d.title() for d in days)}'
    print('Smart meeting created!')
    print(f'  Title:      {s.get(\"title\")}')
    print(f'  Lineage ID: {data[\"lineageId\"]}')
    print(f'  Status:     {data[\"status\"]}')
    print(f'  Duration:   {s.get(\"durationMinMins\")}min')
    print(f'  Schedule:   {sched}')
    print(f'  Ideal time: {s.get(\"idealTime\")}')
    print(f'  Attendees:  {chr(44).join(atts)}')
else:
    print('Error:')
    print(json.dumps(data, indent=2))
"
    ;;

  enable-meeting)
    lid="${1:?Usage: reclaim.sh enable-meeting <lineageId>}"
    if api_retry POST "/api/smart-meetings/$lid/enable" > /dev/null; then
      echo "Enabled smart meeting $lid"
    else
      echo "Failed to enable smart meeting $lid"
      exit 1
    fi
    ;;

  disable-meeting)
    lid="${1:?Usage: reclaim.sh disable-meeting <lineageId>}"
    if api_retry DELETE "/api/smart-meetings/$lid/disable" > /dev/null; then
      echo "Disabled smart meeting $lid"
    else
      echo "Failed to disable smart meeting $lid"
      exit 1
    fi
    ;;

  patch-meeting)
    # Usage: reclaim.sh patch-meeting <lineageId> <json-file-or-string>
    lid="${1:?Usage: reclaim.sh patch-meeting <lineageId> <json-file-or-string>}"
    json_input="${2:?Usage: reclaim.sh patch-meeting <lineageId> <json-file-or-string>}"
    if [ -f "$json_input" ]; then
      payload=$(cat "$json_input")
    else
      payload="$json_input"
    fi
    api_retry PATCH "/api/smart-meetings/$lid?sendUpdates=true" -d "$payload" | python3 -c "
import sys, json
data = json.load(sys.stdin)
if 'activeSeries' in data:
    s = data['activeSeries']
    r = s.get('recurrence', {})
    freq = r.get('frequency', '?')
    interval = r.get('interval', 1)
    days = r.get('idealDays', [])
    monthly = r.get('idealMonthlyDay', {})
    if freq == 'WEEKLY':
        sched = f'every {interval} week(s)'
        if days:
            sched += ' on ' + ','.join(d.title() for d in days)
    elif freq == 'MONTHLY':
        sched = 'monthly'
        if monthly:
            dow = monthly.get('idealDayOfWeek', '?').title()
            wk = monthly.get('idealWeek', '?')
            sched += f' on {dow} (week {wk})'
    else:
        sched = freq
    print(f'Updated smart meeting {data[\"lineageId\"]}')
    print(f'  Title:    {s.get(\"title\")}')
    print(f'  Status:   {data[\"status\"]}')
    print(f'  Duration: {s.get(\"durationMinMins\")}min')
    print(f'  Schedule: {sched}')
else:
    print('Error:')
    print(json.dumps(data, indent=2))
"
    ;;

  delete-smart-meeting)
    lid="${1:?Usage: reclaim.sh delete-smart-meeting <lineageId>}"
    api DELETE "/api/smart-meetings/$lid"
    echo "Deleted smart meeting $lid"
    ;;

  smart-habits)
    api GET /api/smart-habits | python3 -c "
import sys, json
data = json.load(sys.stdin)
print(f'Smart Habits ({len(data)}):')
print()
for h in data:
    s = h['activeSeries']
    title = s.get('title', '?')
    status = h.get('status', '?')
    lid = h['lineageId']
    freq = s.get('recurrence', {}).get('frequency', '?')
    print(f'  [{status}] {title} (ID: {lid}, {freq})')
"
    ;;

  tasks)
    api GET /api/tasks | python3 -c "
import sys, json
data = json.load(sys.stdin)
print(f'Tasks ({len(data)}):')
print()
for t in data:
    title = t.get('title', '?')
    tid = t.get('id', '?')
    status = t.get('eventCategory', '?')
    due = t.get('due', 'no due date')
    mins = t.get('timeChunksRemaining', 0) * 15
    print(f'  [{status}] {title} (ID: {tid})')
    print(f'    Due: {due} | Remaining: {mins}min')
    print()
"
    ;;

  events)
    start="${1:-$(date +%Y-%m-%d)}"
    end="${2:-$(date -d '+1 day' +%Y-%m-%d 2>/dev/null || date -v+1d +%Y-%m-%d)}"
    api GET "/api/events?start=${start}&end=${end}&sourceDetails=true" | python3 -c "
import sys, json
data = json.load(sys.stdin)
print(f'Events ({len(data)}):')
print()
for e in data:
    title = e.get('title', '?')
    start = e.get('eventStart', '?')
    end = e.get('eventEnd', '?')
    cat = e.get('eventCategory', '?')
    print(f'  {start[:16]} - {end[11:16]}  [{cat}] {title}')
"
    ;;

  raw)
    endpoint="${1:?Usage: reclaim.sh raw <endpoint>}"
    shift
    method="${1:-GET}"
    shift || true
    api "$method" "$endpoint" "$@" | python3 -m json.tool
    ;;

  help|*)
    echo "Reclaim AI CLI"
    echo ""
    echo "Usage: reclaim.sh <command> [args]"
    echo ""
    echo "Commands:"
    echo "  me                                    Current user info"
    echo "  smart-meetings                        List all smart meetings"
    echo "  smart-meeting <lineageId>             Get specific smart meeting"
    echo "  create-smart-meeting <json>            Create smart meeting from JSON file or string"
    echo "  patch-meeting <lineageId> <json>       Update smart meeting (PATCH) from JSON file or string"
    echo "  enable-meeting <lineageId>             Enable a disabled smart meeting"
    echo "  disable-meeting <lineageId>            Disable a smart meeting"
    echo "  delete-smart-meeting <lineageId>       Delete a smart meeting"
    echo "  smart-habits                          List all smart habits"
    echo "  tasks                                 List all tasks"
    echo "  events [start] [end]                  List events (default: today)"
    echo "  raw <endpoint> [method] [curl-args]   Raw API call to any endpoint"
    echo "  help                                  Show this help"
    ;;
esac
