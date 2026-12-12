# Fokus CLI

Use `fokus` from a shell or local agent on the same Mac as Fokus. It works without an MCP client or server. The CLI reads saved activity and rules from disk and sends live commands directly to the app through a local message port. It opens no network listener.

## Install or update

From the checkout, run the following commands.

```sh
./scripts/install-cli.sh
fokus --help
fokus status
```

The script builds the `fokus-cli` Swift package product and installs it as `~/.local/bin/fokus`. Set `FOKUS_BIN_DIR` to choose another directory on your PATH. The installer replaces a previous regular file named `fokus` there. It leaves the Mac app and launch agent running.

For live commands, use this fork's Mac app with [local session control enabled](session-control.md#setup). Only the app setup in steps 1 and 2 is needed. Allow Automation for the browsers you use. The CLI detects the bundle ID from `/Applications/Fokus.app`. Set `FOKUS_BUNDLE_ID` to override it. The app owns all writes to its session file.

## Daily use

```sh
fokus today
fokus usage --last 7d --limit 15
fokus usage --from 2026-03-01 --to 2026-03-07 --hourly --json
fokus report --weekly
fokus report --weeks-back 1
fokus unlocks --last 3d
```

Usage counts local calendar days including today. Dates are inclusive. With only `--from`, the range ends today. With only `--to`, it covers that day. The maximum is 366 days. Hourly results combine the same hour across days. A weekly report begins on Monday and includes the same weekdays one week earlier. Today may still be in progress.

The CLI uses Fokus's category and title rules. Focus percent is work divided by work plus distraction. It is omitted when both are zero. The tracker normally saves about once a minute. A missing day has no totals, and corrupt files produce an error. Unlock history is limited to 30 days. Its JSON includes recorded reasons, which can be personal.

## Inspect and control blocking

```sh
fokus status
fokus lists --details
fokus schedule list
fokus check https://example.org/news
fokus block example.org example.net --duration 25m
# Copy the ID printed by block or status.
fokus stop <session-id>
```

- `status` shows live browser and session state. `lists` includes protected sessions and their delayed access windows. `schedule list` displays one-time and weekly schedules. Manage schedules in the app.
- `check` tests saved browser rules locally without visiting the address. It cannot confirm that the browser is responding. Check the specific browser in `status`.
- `block` starts a separate flexible session with 1–25 whole domains, including subdomains. Use 1–240 minutes (`25`, `25m`) or whole hours (`2h`). Up to four temporary control sessions can run at once. Ordinary pauses and temporary unlocks can affect these sessions.
- `stop` takes the full temporary ID. The app uses the same `mcp-` ID prefix for CLI and MCP sessions. Either client can stop those flexible sessions. Neither can end a protected, scheduled or manually started session. Check status before retrying a timed-out command.

## Scripting

Append `--json` to a command for machine-readable output. Success writes to standard output. Errors write to standard error with a nonzero exit status. JSON durations use seconds and timestamps use ISO 8601. Usage dates and weekly schedule times follow the Mac's local time. Use `fokus --generate-completion-script zsh` for shell completions.

By default the CLI reads `~/Library/Application Support/Fokus`. Setting `FOKUS_DATA_DIR` selects a separate directory for offline reads and disables all live commands and real blocked-attempt history. Do not share raw reports or commit personal session files.
