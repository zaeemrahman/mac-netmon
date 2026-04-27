#!/bin/bash
# Outbound snapshot: records currently established outbound connections.
# Format: per-block, prefixed with timestamp header.

set -u

LOG="$HOME/.netmon/logs/outbound.log"
mkdir -p "$(dirname "$LOG")"

ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

{
  printf "=== %s ===\n" "$ts"
  /usr/sbin/lsof -i -P -n 2>/dev/null \
    | awk 'NR==1 || /ESTABLISHED/' \
    | awk '{print $1, $2, $9}' \
    | sort -u
  printf "\n"
} >> "$LOG"
