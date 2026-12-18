# Display chooser

Super+P opens a panel (`ummitos-displays`) with four mode cards: This screen only, Duplicate, Extend, Second screen only. The current mode is lit and the connected outputs are listed. After a change, a confirm row asks "Keep these display settings?" with Revert and Keep; without Keep the old layout returns after 15 s. A detached watchdog restores it even if the shell dies.

## Sub-features

- `displays-open`: `displays toggle` opens the panel, with the current mode card lit and the outputs listed.
- `displays-keys`: Left and Right move the selection and wrap around the four cards; Return applies; Escape closes. Return on the already-lit card does nothing and shows no confirm row; with one output the cards are disabled and the panel says "Only one display is connected".
- `displays-apply`: applying writes the revert script to `$STACK/run/ummitos-displays-revert-<HYPRLAND_INSTANCE_SIGNATURE>.lua` and shows the confirm row with "Reverting in N s" (N counts down from 15).
- `displays-revert`: 15 s without Keep restores the outputs; the revert file is deleted only once the restore command has exited, so a shell that dies mid-revert still leaves it for the watchdog.
- `displays-watchdog`: if the shell dies mid-confirm, the detached watchdog restores the outputs about 15 s later.
- `displays-menu`: right-click on empty desktop shows a "Desktop" menu with "Displays…", "Wallpaper…" and "Settings" (`background/DesktopMenu.qml`).

## How to get to it (user POV)

- Super+P, which calls `displays toggle` (`configs/hypr/hyprland/shortcuts.lua`).
- Right-click on empty desktop, then "Displays…".

## Driving it with verify-ummitos

Preconditions:

- `doctor.sh` is all `ok`.
- A second output. Run `.claude/skills/verify-ummitos/scripts/run.sh hyprctl output create headless VERIFY2`, then `.claude/skills/verify-ummitos/scripts/run.sh hyprctl eval 'hl.monitor({ output = "VERIFY2", disabled = false, mirror = "", mode = "1280x720@60", position = "auto-right", scale = 1 })'`, and wait about 6 s.
- Read state with `.claude/skills/verify-ummitos/scripts/run.sh hyprctl -j monitors all`. `mirrorOf` is the source monitor's numeric id, `"none"` when not mirroring.

Steps (proven 2026-11-04):

- **Open.** Run `.claude/skills/verify-ummitos/scripts/ipc.sh displays toggle`, then `.claude/skills/verify-ummitos/scripts/shot.sh displays-open`. `run.sh hyprctl -j layers` lists `ummitos-displays`; Extend is lit and the outputs are listed.
- **Keys.** `run.sh wtype -k Left` or `-k Right` moves the selection and wraps around the four cards.
- **Apply Duplicate.** From Extend, send Left, then `run.sh wtype -k Return`. VERIFY2 gets `mirrorOf` = the VERIFY id and a resolved position the shell leaves to Hyprland (`auto`). The confirm row shows "Reverting in N s", and `$STACK/run/ummitos-displays-revert-<HYPRLAND_INSTANCE_SIGNATURE>.lua` exists (source `scripts/env.sh` for `$STACK`).
- **Second screen only.** From Extend, Right then Return: VERIFY is off, VERIFY2 on at 0,0, never both off. 15 s later both are back.
- **Twice in a row.** A second apply after a revert writes a fresh revert file again (it carries a timestamp line at the end).
- **Auto-revert.** Wait 15 s without Keep. VERIFY2 is back at 1920,0, `mirrorOf` is `"none"`, and the revert file is gone.
- **Desktop menu.** Move the pointer: `run.sh hyprctl dispatch 'hl.dsp.cursor.move({ x = 700, y = 600 })'`. Run `run.sh wlrctl pointer click right`, then `shot.sh displays-menu`: a menu titled "Desktop" with "Displays…", "Wallpaper…", "Settings" and a "Show on desktop" group of seven switches sits at the pointer (see desktop-menu.md). Click "Displays…" (pointer about 90 px right and 45 px below the click point), or press Down then Return, and the panel opens. A left click elsewhere closes the menu.
- **Watchdog (last; ends the journey).** Apply Duplicate, then at once run `source .claude/skills/verify-ummitos/scripts/env.sh; kill -- -$(cat $STACK/qs.pid)`. About 15 s later the outputs are reverted and the revert file is gone. The test shell is dead afterwards: run `down.sh`, then `up.sh`.
- **Shell killed mid-confirm** (proven 2026-11-27). After an Apply Duplicate wait 2 s, kill only the test shell (`.claude/skills/verify-ummitos/scripts/stop.sh qs KILL`), and relaunch it with the command from `scripts/up.sh` (`in_stack sh -c 'exec setsid "$@"' sh bwrap --dev-bind / / qs -c "$CONFIG_ID"`; copy the full command from `up.sh` rather than typing this shorthand — it also writes `qs.pid` and masks `/dev/video*` and `/dev/media*` under bwrap). While it is down the change stays and the revert file exists; within about 1 s of the relaunch `mirrorOf` is `"none"` again and the file is gone.
- **Failed restore** (proven 2026-11-29). Start the stack with a `hyprctl` first on `PATH` that exits 7 once, when a flag file exists and it gets an `eval` with `mirror = `, and otherwise runs `/usr/bin/hyprctl`. Apply Duplicate, create the flag file, then `ipc.sh displays close`: VERIFY2 is still mirrored and the revert file is still there. About 20 s later `mirrorOf` is `"none"` and the file is gone (the countdown or a watchdog; this does not tell which).

## Gotchas

- A pick is ignored while a display command or a monitor read is running, or a command is queued (a few tens of ms), so two quick clicks apply only the first.
- A shell restart during the confirm undoes the change at once, not after 15 s: the new shell restores any revert file the old one left (proven 2026-11-25 by killing the test shell mid-confirm and relaunching it with the command from `up.sh`).
- With one output the cards are disabled, and Qt 6 still sends hover to disabled items: hovering one must not light it. Prove it on the live session (one monitor): open the panel, warp onto a card, send real motion with `wlrctl pointer move`, `grim`, and compare that card's background with its neighbour (equal = no hover). Proven 2026-11-04 after the owner's recording showed a disabled card lighting.

- `hyprctl dispatch hl.dsp.cursor.move` only warps the pointer: the shell gets no motion, so hover looks never show. To prove hover, warp first, then send real motion with `run.sh wlrctl pointer move 10 10`. Proven 2026-11-04: real hover lights and lifts a card; after a key press the picked card shows only the flat lighter fill; real motion anywhere on the sheet clears that cue. Opening the panel with a still pointer over a card shows no hover until the pointer really moves (enter events are not movement).

- The stack lists a disabled WAYLAND-1 output (harness artifact). It counts as a connected, switched-off output, so Duplicate switches it on as a mirror too ("Mirrors VERIFY"); the revert switches it back. Proven 2026-11-06.
- "This screen" is the monitor focused when the panel opens, not the first one listed. Before opening, make sure VERIFY is focused (it is, unless a window on VERIFY2 took focus), or the modes swap sides.
- The Keep button cannot be clicked reliably from the harness. Keep is proven only by reading the code (`Displays.qml` `keep()`), not on screen.
- Never drive this on the live session: it changes the real monitors.
- The change is runtime only. A Hyprland config reload restores the config's monitors.
