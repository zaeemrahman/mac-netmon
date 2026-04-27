#!/bin/bash
# LAN scan: populates ARP cache via ping sweep, dumps current devices,
# diffs against known baseline, logs new/missing devices.

set -u

LOG="$HOME/.netmon/logs/lan.log"
STATE_DIR="$HOME/.netmon/state"
KNOWN="$STATE_DIR/lan-known.txt"
CURRENT="$STATE_DIR/lan-current.txt"
mkdir -p "$(dirname "$LOG")" "$STATE_DIR"

ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

# Determine local subnet from default gateway and active interface.
gw="$(/sbin/route -n get default 2>/dev/null | awk '/gateway/ {print $2}')"
iface="$(/sbin/route -n get default 2>/dev/null | awk '/interface/ {print $2}')"

if [ -z "$gw" ] || [ -z "$iface" ]; then
  printf "%s\tno-default-route\n" "$ts" >> "$LOG"
  exit 0
fi

# Compute /24 from gateway IP (good enough for most home networks).
subnet_prefix="${gw%.*}"

# Ping sweep to populate ARP cache (parallel, 1 ping each, short timeout).
for i in $(seq 1 254); do
  ip="${subnet_prefix}.${i}"
  /sbin/ping -c 1 -W 200 -t 1 "$ip" >/dev/null 2>&1 &
done
wait

# Dump current devices: IP and MAC.
/usr/sbin/arp -a -n 2>/dev/null \
  | awk -F'[()]' '/at/ {ip=$2; getline_mac=$0; sub(/.*at /, "", getline_mac); sub(/ on .*/, "", getline_mac); print ip" "getline_mac}' \
  | sort -u > "$CURRENT"

# If no baseline exists, save current as baseline and log it.
if [ ! -f "$KNOWN" ]; then
  cp "$CURRENT" "$KNOWN"
  printf "%s\tbaseline-saved\t%d devices\n" "$ts" "$(wc -l < "$KNOWN" | tr -d ' ')" >> "$LOG"
  exit 0
fi

# Diff: anything in CURRENT not in KNOWN = new; anything in KNOWN not in CURRENT = missing.
new_devices="$(comm -23 "$CURRENT" "$KNOWN")"
missing_devices="$(comm -13 "$CURRENT" "$KNOWN")"

if [ -n "$new_devices" ]; then
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    printf "%s\tnew\t%s\n" "$ts" "$line" >> "$LOG"
  done <<< "$new_devices"
fi

if [ -n "$missing_devices" ]; then
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    printf "%s\tmissing\t%s\n" "$ts" "$line" >> "$LOG"
  done <<< "$missing_devices"
fi

# If nothing changed, log a quiet heartbeat once per scan so we know it ran.
if [ -z "$new_devices" ] && [ -z "$missing_devices" ]; then
  printf "%s\tno-change\t%d devices\n" "$ts" "$(wc -l < "$CURRENT" | tr -d ' ')" >> "$LOG"
fi
