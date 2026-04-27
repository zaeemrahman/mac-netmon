#!/bin/bash
# Heartbeat: writes one line per minute. Gaps in this log = downtime windows.
# Format: ISO8601<TAB>power=<state><TAB>net=<reachable>

set -u

LOG="$HOME/.netmon/logs/heartbeat.log"
mkdir -p "$(dirname "$LOG")"

ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

# Power source: "AC" if plugged in, "Battery" if running on battery, "Unknown" otherwise.
power="$(/usr/bin/pmset -g ps 2>/dev/null | head -1 | sed -E "s/.*'([^']+) Power'.*/\1/" | tr -d ' ' || echo Unknown)"
[ -z "$power" ] && power="Unknown"

# Network reachability: 1 ping to 1.1.1.1 with 2s timeout.
if /sbin/ping -c 1 -W 2000 1.1.1.1 >/dev/null 2>&1; then
  net="up"
else
  net="down"
fi

printf "%s\tpower=%s\tnet=%s\n" "$ts" "$power" "$net" >> "$LOG"
