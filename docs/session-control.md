# Local session control

The [local CLI](cli.md) can use the app directly. For other AI clients, the optional MCP integration keeps the six analytics tools available by default. It adds three opt-in tools for the locally built Mac app. The published upstream DMG does not include them.

## Setup

1. Choose a bundle identifier and save it in the ignored file `.fokus-local` as `FOKUS_BUNDLE_ID=local.example.fokus`.
2. Run `defaults write local.example.fokus enableSessionControl -bool true` with your chosen ID, then build and launch with `./scripts/install-local.sh`. This script replaces the copy in Applications and installs a login agent. Back up existing data before switching builds.
3. Allow browser automation for each browser you use. For MCP only, use a trusted local MCP client with the following server entry, substituting the same bundle ID.

```json
{
  "mcpServers": {
    "fokus": {
      "command": "/Applications/Fokus.app/Contents/MacOS/fokus-mcp",
      "env": {
        "FOKUS_BUNDLE_ID": "local.example.fokus",
        "FOKUS_CONTROL": "1"
      }
    }
  }
}
```

A local MCP client launches the executable on demand and exchanges JSON-RPC messages through standard input and output. There is no network endpoint for remote clients.

For analytics only, omit `FOKUS_CONTROL`. To disable the app's listener, set the app preference to false and restart the app. Demo data directories disable control.

## Tools

- `fokus_status` returns session IDs, expiry times, protected and paused flags, and browser connection states. Check the specific browser you use. A connected browser can still time out during a scan.
- `fokus_start_session` takes `{"domains":["example.org"],"minutes":25}`. It creates a flexible session for 1–25 domains and 1–240 whole minutes. Up to four MCP sessions may run concurrently. Existing temporary unlocks still apply to ordinary sessions.
- `fokus_stop_session` takes `{"session_id":"mcp-…"}`. It can end only an active, flexible MCP session.

The app processes requests on its main run loop, saves changes and updates enforcement. If a request times out, check status before retrying. The server never writes the session file. The local message port trusts processes in the user's login session, without per-client authentication. Enabling this feature allows other local processes in that session to call the same limited operations. No TCP listener is opened.

## Protected sessions

A session snapshot with a `protection` object stays active until its end date. Standard pauses, ordinary unlocks and MCP stop requests cannot release it. An optional `window` with positive `waitMinutes` and `openMinutes` allows a delayed break from that session only. Use **Focus** or **Unlock** to start or cancel the wait or end access early. Closing the window does not cancel a pending wait. Time asleep counts toward both intervals. Hard Mode cancels these breaks.

The protection object has `blockedPaths` and `allowedPaths` arrays. Rules such as `example.org/*/games*` use a host, path segments and an optional trailing prefix wildcard. The browser adapter ignores queries and fragments. Exceptions only affect their own list. A host-only network filter cannot implement these path rules.

Protected sessions are configured at import time. Editing an ordinary quick-start list does not change an existing protected snapshot. These are voluntary app-level controls. Browser blocking depends on the app running, Automation access and a responding browser. This fork does not implement system-wide network filtering or prevent removal by a Mac administrator.
