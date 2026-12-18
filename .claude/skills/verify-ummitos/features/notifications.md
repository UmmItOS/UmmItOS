# Notifications

The shell is the session's notification server. A notification shows as a toast at the top right, which times out after 6 s unless the sender sets its own timeout (hovering pauses it); a critical one stays. Do-not-disturb hides toasts and mutes the chime. Non-transient notifications are kept in a history panel (newest 60, oldest dropped), grouped by app. The panel opens from the bar's bell, by IPC, or from the SAO menu's message card.

## Sub-features

- `notif-toast`: a notification sent over D-Bus shows as a toast with the app name, the time, the summary and the body.
- `notif-panel`: the panel lists it under its app, with a count next to the title.
- `notif-clear`: clearing the history leaves "Nothing here." ("Nothing here. Do not disturb is on." while DND is on; the panel's bell button is a second way to turn DND on). IPC `clear` acts at once; the panel button is a two-step "Clear all" / "Clear all?".
- `notif-dnd`: with Do not disturb on, no toast appears, the bell shows `notifications_off`, and the history still records the notification.

## How to get to it (user POV)

- Any app sends a notification (`notify-send`, a browser, a chat app).
- Click the bell in the bar, or use IPC `notifications toggle | close | clear | dnd`. No key is bound by default.

## Driving it with verify-ummitos

Preconditions:

- `doctor.sh` is all `ok`.
- The panel is closed.
- About 20 s have passed since `up.sh` (the health check posts 20 s after start, `Theme.doctorStart`). The health check's critical toast stays on screen (critical toasts never time out), so judge each step by the toast it adds, not by an empty column (see Gotchas).

Steps (all proven 2026-10-29):

- **Send.** Run `.claude/skills/verify-ummitos/scripts/run.sh timeout 10 notify-send -a Verify "Hello from verify-ummitos" "Body line"`. The exit code is 0.
- **Toast.** Wait about 1 s, then run `.claude/skills/verify-ummitos/scripts/shot.sh notif-toast`. The top right shows a card with `Verify`, `Hello from verify-ummitos` and `Body line`.
- **Panel.** Run `.claude/skills/verify-ummitos/scripts/ipc.sh notifications toggle`, wait about 1 s, then `.claude/skills/verify-ummitos/scripts/shot.sh notif-panel`. the panel total also counts the health-check entry once it has posted, so expect more than 1 in total; the group `Verify` with the same entry is the check. A toast less than 6 s old is still up, moved left of the panel. Close with `.claude/skills/verify-ummitos/scripts/ipc.sh notifications close`.
- **Clear.** Run `.claude/skills/verify-ummitos/scripts/ipc.sh notifications clear`, reopen the panel and take a shot. Expect "Nothing here.", then close it.
- **DND.** Wait 7 s so the earlier toasts expire. Run `.claude/skills/verify-ummitos/scripts/ipc.sh notifications dnd`, send "DND test", and take a shot: no new toast, and the bell is struck through. Open the panel: "DND test" is listed. Close it and run `dnd` again.

## Gotchas

- History is only in memory, with no state file. A hot reload (any QML save) wipes it and every open toast, so wait for a new `Configuration Loaded` before you start.
- Transient notifications (`notify-send -e`) toast but never reach the history.
- In the test stack the health check runs 20 s after start and posts "Health check: N to look at" from `UmmItOS`, where N is the count of `doctor.sh` fail lines (one per missing `~/script` file in the fake HOME), so it is not always 1. Expect it in the panel, and expect it to repopulate the count after `clear` if it posts after the clear.
- Sounds are silent: the chime goes through `Sounds.play` (`pw-play`), and the stack has no PipeWire.
