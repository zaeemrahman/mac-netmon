#!/bin/bash
# External status: pings/curls a fixed target list, appends results.
# Format: ISO8601<TAB>target<TAB>kind<TAB>rtt_ms_or_status<TAB>extra

set -u

LOG="$HOME/.netmon/logs/external.log"
mkdir -p "$(dirname "$LOG")"

ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

ping_target() {
  local target="$1"
  local rtt
  rtt="$(/sbin/ping -c 1 -W 2000 "$target" 2>/dev/null | awk -F'time=' '/time=/ {print $2}' | awk '{print $1}')"
  if [ -z "$rtt" ]; then rtt="timeout"; fi
  printf "%s\t%s\tping\t%s\t-\n" "$ts" "$target" "$rtt" >> "$LOG"
}

http_target() {
  local target="$1"
  local out code rtt
  out="$(/usr/bin/curl -s -o /dev/null -w "%{http_code} %{time_total}" --max-time 5 "$target" 2>/dev/null)"
  if [ -z "$out" ]; then
    printf "%s\t%s\thttp\ttimeout\t-\n" "$ts" "$target" >> "$LOG"
    return
  fi
  code="$(echo "$out" | awk '{print $1}')"
  rtt="$(echo "$out" | awk '{print $2*1000}')"
  printf "%s\t%s\thttp\t%s\t%sms\n" "$ts" "$target" "$code" "$rtt" >> "$LOG"
}

# ICMP targets
ping_target 1.1.1.1
ping_target 8.8.8.8

# Default gateway (first hop)
gw="$(/sbin/route -n get default 2>/dev/null | awk '/gateway/ {print $2}')"
[ -n "$gw" ] && ping_target "$gw"

# HTTPS targets
http_target https://www.cloudflare.com
http_target https://www.google.com
http_target https://github.com

# Cloudflare overall status (component: api.cloudflare.com / overall page)
cf_status="$(/usr/bin/curl -s --max-time 5 https://www.cloudflarestatus.com/api/v2/status.json 2>/dev/null | /opt/homebrew/bin/jq -r '.status.indicator' 2>/dev/null)"
[ -z "$cf_status" ] && cf_status="unknown"
printf "%s\t%s\tstatus\t%s\t-\n" "$ts" "cloudflare" "$cf_status" >> "$LOG"

# AWS status: count any non-Service-is-operating entries.
aws_status="$(/usr/bin/curl -s --max-time 5 https://status.aws.amazon.com/data.json 2>/dev/null | /opt/homebrew/bin/jq -r '.archive | length' 2>/dev/null)"
[ -z "$aws_status" ] && aws_status="unknown"
printf "%s\t%s\tstatus\t%s\t-\n" "$ts" "aws-archive-count" "$aws_status" >> "$LOG"
