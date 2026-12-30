# Switcher (Alt+Tab)

## What it is

Alt+Tab is a sliding strip of workspace cards (`switcher/SwitcherWindow.qml`, state in `switcher/Switcher.qml`). The SAO menu's Party opens the same strip. Keys go through `Switcher.act()` (Alt/Meta release bypasses it and calls `release()` directly).

## Driving it with verify-ummitos

`wtype` cannot press Alt+Tab here: its own keymap does not match Hyprland's binds, and the Tab reaches the focused window. Drive the shortcuts instead (proven 2026-12-10):

- Windows on four workspaces (`hl.dsp.focus({ workspace = N })`, then `setsid kitty --title "workspace N"`).
- Open and step: `run.sh hyprctl dispatch 'hl.dsp.global("quickshell:switcherNext")'`; `switcherPrev` goes back; `switcherCommit` is the Alt release, which does nothing while the strip is pinned. `ipc.sh switcher commit` confirms and closes it.
- `shot.sh` 0.1 s after a step shows the strip mid-slide; 1.2 s later it has settled. `run.sh hyprctl -j layers` lists `ummitos-switcher` while open.

- Did it land on the card? After `ipc.sh switcher commit` wait 0.5 s and compare `run.sh hyprctl -j activeworkspace` with the marked card. Do it at least ten times: before the fix of 2026-12-30 about half of them came back to the old workspace. `workspacev2` must appear once on Hyprland's event socket (`.socket2.sock`), not twice.
- Clicking a side card: `run.sh wlrctl pointer move <dx> <dy>` onto it, wait 0.6 s for the row to slide, then `wlrctl pointer click left`. It must open the marked card.

## Gotchas

- `hyprctl dispatch 'hl.dsp.global(...)'` sends `pressed`; a real release bind sends `released`. So this recipe never proves the release path: it was the reason a switcher that never closed on the owner's laptop passed here. `wtype` cannot press a bind in the stack either (even with Alt_L and Tab as keys), so the release is held only by `check-switcher.mjs` (the shortcut must listen for `onReleased`) and by Hyprland's source (`invokeBind` passes the key state).

- The real Alt release cannot be sent from a terminal; `check-switcher.mjs` holds the key table, and the layered ways out (Esc, Enter, and — only after unpinning with P/Space — both Alt releases and any key without Alt) were not driven with real keys. From the normal Alt+Tab entry the strip opens pinned, so the release exits are inert until unpinned.
- `Hyprland.focusedWorkspace` is one step behind after a commit; `Switcher.currentId` replaces it as the start card (checked 2026-12-10: 4+1 tab→1, 1+1→2, 2+2→4, 4+4→4, all stay open until `ipc switcher commit`). `switcherCommit` (the Alt release) no longer closes Alt+Tab, since it opens pinned.
- The cards' bands at top and bottom are the card's aspect (`Theme.switcher.aspect`) against a 16:9 screen.
