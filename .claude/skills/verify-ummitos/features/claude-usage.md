# Claude Code usage card

## What it is

A desktop card with Claude Code's 5-hour and weekly usage, fed by Claude Code's own status line (`script/misc/claude-statusline.sh`) into `claude-usage.db`. Code: `configs/quickshell/services/ClaudeUsage.qml` and `desktop/ClaudeCard.qml`.

## Sub-features

- `claude-install`: switching the card on adds our `statusLine`; off removes it. Another status line is left alone and the card says so.
- `claude-states`: no numbers yet, bars with reset times, amber from 75% and red from 90%, "Reset since last seen (estimate)" once a reset time passes.
- `claude-other`: after a reply without limits the card says "This login has no usage limits to show."
- `claude-absent`: without Claude Code the card and the Settings switch say "You don't have Claude Code.", and nothing is written.

## How to get to it (user POV)

- Settings, Misc, "Claude Code usage", or the desktop right-click menu.

## Driving it with verify-ummitos

Steps (proven 2026-12-02, at 1920×1080):

- **Setup.** Write `claude=1` to the fake HOME's `.config/ummitos/desktop.conf` and restart the stack's qs. `.claude/settings.json` gains the `statusLine`.
- **Data.** Pipe `{"session_id":"a","rate_limits":{"five_hour":{"used_percentage":42,"resets_at":<now+8000>}}}` to the script through `run.sh bash -c`; the card changes within 3 s.
- **No limits.** Pipe `{"session_id":"b","context_window":{"current_usage":{"input_tokens":9}}}`.
- **Reset.** Feed a `resets_at` 20 s ahead and wait 60 s: that bar reads 0% and says it is an estimate. Live re-check 2026-12-12 did not reproduce this in either order: on a clean DB the expired row shows the no-limits text, and with the +8000 s Data row present the +20 s row is shadowed (the card keeps the greatest-`resets` row per window) and the bar stays at 42%. Treat Reset as not proven until the product behaviour is re-checked.
- **Absent.** Restart the stack's qs as `bwrap --dev-bind / / --ro-bind /dev/null /usr/bin/claude qs -c "$CONFIG_ID"` (sufficient only if `/usr/bin/claude` is the sole `claude`; the script also treats any `claude` on PATH or `$HOME/.local/bin/claude` as installed).
- **Switch.** On the Misc page the toggle is at (893, 627) (re-measured 2026-12-10; the page has grown, so measure again after a new row).

## Gotchas

- The wipe page scans when the shell starts, so seed the database before restarting qs.
