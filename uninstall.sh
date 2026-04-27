#!/bin/bash
# netmon uninstaller.
# - Unloads & deletes launchd plists.
# - Removes symlinks from ~/.local/bin.
# - Leaves runtime data (~/.netmon/) untouched unless --purge is passed.
# - Leaves Homebrew dependencies alone.

set -uo pipefail

LAUNCH_AGENTS="$HOME/Library/LaunchAgents"
BIN_DIR="$HOME/.local/bin"
RUNTIME_DIR="$HOME/.netmon"

LABELS=(
  com.zaeem.netmon.heartbeat
  com.zaeem.netmon.external-status
  com.zaeem.netmon.outbound-snapshot
  com.zaeem.netmon.lan-scan
)

PURGE=0
[ "${1:-}" = "--purge" ] && PURGE=1

echo "==> Unloading launchd jobs"
for label in "${LABELS[@]}"; do
  launchctl unload "$LAUNCH_AGENTS/$label.plist" 2>/dev/null || true
  rm -f "$LAUNCH_AGENTS/$label.plist"
  echo "    $label"
done

echo "==> Removing command symlinks from $BIN_DIR"
for cmd in net-where net-speed net-who net-remote net-lan net-status net-down net-report; do
  if [ -L "$BIN_DIR/$cmd" ]; then
    rm "$BIN_DIR/$cmd"
    echo "    $cmd"
  fi
done

if [ "$PURGE" -eq 1 ]; then
  echo "==> Purging runtime data ($RUNTIME_DIR)"
  rm -rf "$RUNTIME_DIR"
else
  echo "==> Runtime data preserved at $RUNTIME_DIR"
  echo "    re-run with --purge to delete logs and state"
fi

echo
echo "Done. Homebrew packages (netdata, mtr, nmap, speedtest-cli, jq) untouched."
echo "Remove them with: brew uninstall netdata mtr nmap speedtest-cli jq"
