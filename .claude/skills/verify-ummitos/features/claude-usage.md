# Claude Code usage card

## What it is

A desktop card with Claude Code's 5-hour and weekly usage. Claude Code hands the numbers to its status line (`script/misc/claude-statusline.sh`), which keeps them in `claude-usage.db`. Code: `configs/quickshell/services/ClaudeUsage.qml` and `desktop/ClaudeCard.qml`.

## Sub-features

- `claude-install`: switching the card on adds our `statusLine` to Claude Code's settings; off removes it. Another status line is left alone and the card says so.
- `claude-states`: no numbers yet, bars with reset times, amber from 75% and red from 90%, and "Reset since last seen (estimate)" once a reset time passes.
- `claude-open`: "Running" or "Not running", from `pgrep -x claude`.

- `claude-absent`: without Claude Code the card and the Settings switch say "You don't have Claude Code.", and nothing is written.

- `claude-login`: not logged in, or a login without plan limits, is said on the card; a stub `claude` in `~/.local/bin` of the fake HOME that prints the status JSON drives it.

## How to get to it (user POV)

- Settings, Misc, "Claude Code usage", or the desktop right-click menu.

## Driving it with verify-ummitos

Steps (proven 2026-12-02, at 1920×1080):

- **Setup.** In the fake HOME make `.claude/`, write `claude=1` to `.config/ummitos/desktop.conf`, and restart the stack's qs. `.claude/settings.json` gains the `statusLine`.
- **Data.** Pipe `{"session_id":"a","rate_limits":{"five_hour":{"used_percentage":42,"resets_at":<now+8000>}}}` to the script through `run.sh bash -c`, wait 12 s, `shot.sh claude`.
- **Reset.** Feed a `resets_at` 20 s ahead and wait 35 s: that bar reads 0% and says it is an estimate.
- **Switch.** On the Misc page the toggle is at (892, 374).

- **Absent.** Restart the stack's qs as `bwrap --dev-bind / / --ro-bind /dev/null /usr/bin/claude qs -c "$CONFIG_ID"` with a fake HOME. Then `mkdir -p .claude .local/bin` and put an executable `claude` in `.local/bin`: the card changes the next time a `claude` process appears.

- **Closed.** Give qs its own process list (`bwrap --dev-bind / / --unshare-pid --proc /proc qs -c "$CONFIG_ID"`) and the card says "Not running". `check-claude-quiet.sh` uses this to count what runs.

## Gotchas

- "Running" is true in the stack whenever Claude Code runs on the host: processes are shared.
- The wipe page scans when the shell starts, so seed the database before restarting qs.
