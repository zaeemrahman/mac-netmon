#!/bin/bash
# netmon installer — idempotent.
# - Symlinks bin/* into ~/.local/bin (assumed already on PATH).
# - Templates plists with absolute paths and installs them to ~/Library/LaunchAgents.
# - Creates runtime dirs ~/.netmon/{logs,state}.
# - Loads launchd jobs.

set -euo pipefail

NETMON_HOME="$( cd -P "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
LAUNCH_AGENTS="$HOME/Library/LaunchAgents"
BIN_DIR="$HOME/.local/bin"
RUNTIME_DIR="$HOME/.netmon"

LABELS=(
  com.zaeem.netmon.heartbeat
  com.zaeem.netmon.external-status
  com.zaeem.netmon.outbound-snapshot
  com.zaeem.netmon.lan-scan
)

echo "==> netmon install"
echo "    project:  $NETMON_HOME"
echo "    runtime:  $RUNTIME_DIR"
echo "    bin:      $BIN_DIR"

echo "==> Checking dependencies"
missing=()
for cmd in netdata mtr nmap speedtest jq; do
  command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
done
if [ ${#missing[@]} -gt 0 ]; then
  echo "    missing: ${missing[*]}"
  echo "    install with: brew install netdata mtr nmap speedtest-cli jq"
  exit 1
fi
echo "    all dependencies present"

echo "==> Creating runtime dirs"
mkdir -p "$RUNTIME_DIR/logs" "$RUNTIME_DIR/state" "$BIN_DIR" "$LAUNCH_AGENTS"

echo "==> Symlinking commands into $BIN_DIR"
for src in "$NETMON_HOME"/bin/net-*; do
  name="$(basename "$src")"
  ln -sf "$src" "$BIN_DIR/$name"
  echo "    $name"
done

echo "==> Installing launchd plists"
for label in "${LABELS[@]}"; do
  template="$NETMON_HOME/launchd/$label.plist"
  target="$LAUNCH_AGENTS/$label.plist"
  if [ ! -f "$template" ]; then
    echo "    missing template: $template" >&2
    exit 1
  fi
  # sed delimiter: pipe (NETMON_HOME contains slashes and possibly spaces).
  sed -e "s|__NETMON_HOME__|$NETMON_HOME|g" -e "s|__HOME__|$HOME|g" "$template" > "$target"
  echo "    $label.plist"
done

echo "==> Reloading launchd jobs"
for label in "${LABELS[@]}"; do
  launchctl unload "$LAUNCH_AGENTS/$label.plist" 2>/dev/null || true
  launchctl load "$LAUNCH_AGENTS/$label.plist"
done

echo "==> Loaded jobs"
launchctl list | grep zaeem.netmon || echo "    (none — something went wrong)"

echo
echo "Done."
echo "  - Open a NEW terminal (or 'source ~/.zshrc') to pick up PATH."
echo "  - Verify with: net-report"
echo "  - First-time LAN baseline: net-lan"
echo "  - Optional: brew services start netdata  (dashboard at http://localhost:19999)"
