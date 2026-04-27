# netmon

A free/open-source network and security monitoring stack for macOS. Designed to answer the diagnostic questions a Mac owner actually asks when something feels off:

- Where is the slowdown — me, my router, my ISP, or the destination service?
- Is a major service like Cloudflare or AWS having an incident right now?
- What is my Mac talking to in the background? Anything suspicious?
- Is anyone connected to my Mac remotely (SSH, Screen Sharing, Remote Management)?
- What devices are on my LAN — and is any of them new?
- When was I offline last week, and did the system crash or just lose power?

Two layers:

1. **Continuous** — four launchd jobs write structured logs in the background, plus an optional Netdata dashboard and the LuLu firewall.
2. **On-demand** — a set of `net-*` shell commands you run from any terminal when you want to investigate.

---

## Project layout

```
netmon/
├── README.md
├── install.sh                  # idempotent installer
├── uninstall.sh                # reverses install (runtime data preserved unless --purge)
├── bin/                        # toolkit commands (symlinked into ~/.local/bin on install)
│   ├── net-where               # where is the latency? (mtr, hop-by-hop)
│   ├── net-speed               # real up/down/ping (speedtest)
│   ├── net-who                 # what is my Mac talking to right now?
│   ├── net-remote              # is anyone connected to me?
│   ├── net-lan                 # what's on my network? (with baseline diff)
│   ├── net-status              # is a major service down? (Cloudflare/AWS)
│   ├── net-down                # when was I offline / did I crash?
│   └── net-report              # one-page summary of last 24h
├── workers/                    # background scripts driven by launchd
│   ├── heartbeat.sh            # per-minute liveness ping; gaps = downtime
│   ├── external-status.sh      # per-5-min ICMP/HTTPS to fixed targets
│   ├── outbound-snapshot.sh    # per-5-min lsof of established connections
│   └── lan-scan.sh             # per-hour LAN scan + baseline diff
└── launchd/                    # plist templates with __NETMON_HOME__ / __HOME__ placeholders
    ├── com.zaeem.netmon.heartbeat.plist
    ├── com.zaeem.netmon.external-status.plist
    ├── com.zaeem.netmon.outbound-snapshot.plist
    └── com.zaeem.netmon.lan-scan.plist
```

Runtime data lives in `~/.netmon/`:

```
~/.netmon/
├── logs/        # append-only logs (heartbeat.log, external.log, outbound.log, lan.log)
└── state/       # baselines (lan-known.txt, lan-current.txt)
```

---

## Install

### 1. Dependencies (Homebrew)

```sh
brew install netdata mtr nmap speedtest-cli jq
```

Notes:
- `mtr` requires sudo at runtime — `net-where` will prompt.
- `netdata` is optional; only needed if you want the live dashboard at `http://localhost:19999`.

### 2. Run the installer

```sh
cd "/path/to/netmon"
./install.sh
```

The installer:
- Verifies Homebrew dependencies are present.
- Creates `~/.netmon/{logs,state}` and `~/.local/bin` if missing.
- Symlinks `bin/net-*` into `~/.local/bin/`.
- Substitutes the project path into the launchd plist templates and writes them to `~/Library/LaunchAgents/`.
- Loads all four launchd jobs.

### 3. Pick up PATH

`~/.local/bin` must be on your PATH. If your shell is zsh and you don't already have `export PATH="$HOME/.local/bin:$PATH"` in `~/.zshrc`, add it.

After install, **open a new terminal** (or `source ~/.zshrc`) so the running shell sees the new commands.

### 4. Optional extras

**Netdata dashboard:**
```sh
brew services start netdata
open http://localhost:19999
```

**LuLu firewall** (outbound connection prompts + history):
1. Download the latest DMG from <https://github.com/objective-see/LuLu/releases>.
2. Mount, copy `LuLu.app` to `/Applications/`, eject.
3. Launch LuLu — macOS will pop a dialog asking you to approve its network extension. Click "Open System Settings" and allow it under Network → Filters.
4. Walk through the LuLu first-run wizard (recommended: allow Apple programs + already-installed apps; manual review for new ones).

### 5. First run

```sh
net-lan       # establish LAN device baseline
net-report    # see everything plumbed correctly
```

---

## Toolkit cheatsheet

| Command       | Question it answers                                                        |
|---------------|----------------------------------------------------------------------------|
| `net-where`   | Where is the latency? (mtr report; sudo prompt)                            |
| `net-speed`   | What are my real up/down/ping right now?                                   |
| `net-who`     | What is my Mac talking to right now? (per-process outbound)                |
| `net-remote`  | Is anyone connected to me? (SSH, Screen Sharing, login history)            |
| `net-lan`     | What's on my LAN? (with diff vs `net-lan --baseline`)                      |
| `net-status`  | Is a major service down? (Cloudflare/AWS + recent monitoring history)      |
| `net-down`    | When was I offline / did I crash? (heartbeat gaps + pmset shutdown causes) |
| `net-report`  | One-page summary of the last 24 hours.                                     |

---

## Logs

All in `~/.netmon/logs/`, plain-text, append-only, ISO 8601 UTC timestamps. Safe to `grep`, `tail -f`, or open in any editor.

### `heartbeat.log` (per-minute)

```
2026-04-27T12:53:58Z<TAB>power=AC<TAB>net=up
```

`net=down` means the per-minute ping to 1.1.1.1 timed out. Gaps between consecutive timestamps > 90s indicate a downtime window — the Mac was off, asleep, or otherwise unable to run the heartbeat job.

### `external.log` (per 5 min)

Tab-separated: `timestamp<TAB>target<TAB>kind<TAB>value<TAB>extra`. Examples:

```
2026-04-27T12:53:58Z  1.1.1.1                   ping    24.317                -
2026-04-27T12:53:58Z  https://www.cloudflare.com http     200                   498.164ms
2026-04-27T12:53:58Z  cloudflare                status  minor                 -
2026-04-27T12:53:58Z  aws-archive-count         status  unknown               -
```

`cloudflare` status values follow the Cloudflare status API: `none` (operational), `minor`, `major`, `critical`.

### `outbound.log` (per 5 min)

Per-block snapshots of established outbound connections, prefixed with a UTC timestamp header. Use `net-who` for a live snapshot.

### `lan.log` (per hour)

Records changes vs the saved baseline:

```
2026-04-27T13:00:00Z  new      192.168.1.42 a4:5e:60:xx:xx:xx
2026-04-27T13:00:00Z  missing  192.168.1.13 b8:27:eb:xx:xx:xx
2026-04-27T14:00:00Z  no-change  8 devices
```

Reset the baseline with `net-lan --baseline` after intentional changes.

---

## How downtime detection works

The heartbeat job runs every 60 seconds and writes one line to `heartbeat.log`. When the Mac is off (power outage, shutdown, kernel panic, sleep), the job naturally stops — and that gap *is* the signal. `net-down` analyzes the log for gaps > 90 seconds and cross-references each gap with:

- `pmset -g log` — macOS records the cause of every shutdown (`Previous Shutdown Cause`).
- `/Library/Logs/DiagnosticReports/*.panic` — kernel panic crash reports.

Common shutdown cause codes:

| Code  | Meaning                                |
|------:|----------------------------------------|
| `5`   | Clean user shutdown                    |
| `3`   | Hard restart (button held)             |
| `-60` | Uncorrectable error                    |
| `-64` | Hardware power-off                     |
| `-86` | Thermal shutdown                       |
| `-128`| Power loss / unexpected                |

This means power outages and crashes look distinct in the log — a `-128` after a 35-minute gap is a power loss; a `5` after a clean reboot is a user shutdown; a `.panic` file appearing during the gap is a kernel panic.

---

## Architecture notes

- **Why launchd, not cron?** macOS deprecated cron in favor of launchd. Launchd is more reliable, survives reboots, and supports `RunAtLoad` so the heartbeat starts immediately.
- **Why log to plain text?** Grep-able, append-only, no DB to corrupt, no schema migration. Easy to ship to a remote system later if desired.
- **Why ICMP to 1.1.1.1?** Cloudflare's anycast DNS responds quickly globally and never blocks ICMP. A timeout almost certainly means *your* network is down (not theirs).
- **Why not `nmap` for routine LAN scans?** A passive ARP-cache read (after a ping sweep) is enough to detect *new* devices on the LAN and avoids triggering router or IDS alerts. Use `nmap` manually when you want service fingerprinting.
- **Why no SaaS / off-host monitoring?** Off-host is the right choice if you need someone to alert you when the Mac is fully offline. For now, the heartbeat-gap signal works retrospectively. Add a Healthchecks.io ping or Uptime Kuma later if you want push alerts.

---

## Uninstall

```sh
./uninstall.sh             # remove launchd jobs + bin symlinks; keep logs
./uninstall.sh --purge     # also delete ~/.netmon/
```

This does **not** uninstall Homebrew packages. Remove them manually with:

```sh
brew services stop netdata
brew uninstall netdata mtr nmap speedtest-cli jq
```

LuLu has its own uninstaller bundled in the DMG.

---

## Troubleshooting

**`command not found: net-something`**
- `~/.local/bin` is not on your PATH, or your shell predates the install.
- Fix: open a new terminal, or `source ~/.zshrc`, or add `export PATH="$HOME/.local/bin:$PATH"` to `~/.zshrc`.

**Launchd jobs are loaded but logs aren't growing**
- Check error files: `cat ~/.netmon/logs/_launchd-*.err`
- Check job is loaded: `launchctl list | grep zaeem.netmon` (PID 0 means never run; `-` means loaded but waiting for next interval).
- Force-run a job: `launchctl start com.zaeem.netmon.heartbeat`.

**`net-where` asks for password every time**
- That's `mtr` needing root. To skip the prompt, either add a sudoers rule scoped to mtr only, or use the slower `traceroute` instead.

**Outbound log shows weird process names like `2.1.119`**
- `lsof` can show truncated names for processes whose binary path includes a version string. Cross-reference the PID in Activity Monitor for the real name.

**LAN baseline keeps drifting**
- Mobile devices coming and going on Wi-Fi look like `new` then `missing`. After your devices settle, run `net-lan --baseline` to accept current state.

---

## License

Personal use. No license file — repurpose freely for yourself.
