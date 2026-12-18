# Tidy workspaces

## What it is

A bar button (in the » tool cluster) that renumbers the focused monitor's workspaces with windows to 1, 2, 3 … in order (skipping IDs already taken by other monitors, so on a second monitor it may start at 2), or leaves an empty workspace for the nearest one with windows. No hotkey or IPC target. Code: `configs/quickshell/services/WorkspaceTidy.qml`, the button in `bar/Bar.qml`.

## Sub-features

- `tidy-renumber`: windows on 3, 5 and 7 end up on 1, 2 and 3 (single-monitor case); the active workspace is refocused on its renumbered target (windows move with `follow=false`, so per-window focus is not guaranteed beyond the one-window recipe).
- `tidy-empty`: on an empty workspace, the button goes to the nearest one with windows.
- `tidy-state`: the button is dimmed when there is nothing to do ("Workspaces are already tidy" is its hover tooltip/accessible name, not inline text).

## How to get to it (user POV)

- Click » in the bar, then the numbered-list icon next to the terminal.

## Driving it with verify-ummitos

Steps (proven 2026-12-10, at 1920×1080):

- **Windows.** For each of 3, 5 and 7: `run.sh hyprctl dispatch 'hl.dsp.focus({ workspace = N })'`, then `run.sh sh -c 'setsid kitty --title wN >/dev/null 2>&1 &'`. Go back to 5.
- **Press.** Click » then the button (shoot the bar first: » moves right by about 19 px for every workspace dot (10 px dot + 8 px spacing, measured at (374, 21) with one workspace and (412, 21) with three); the button was at (491, 21) with three).  `run.sh hyprctl clients -j` shows the windows on 1, 2 and 3, and the active workspace is 2.
- **Empty.** Focus workspace 9 and press again: the active workspace becomes 3.

## Gotchas

- `hyprctl dispatch workspace N` does nothing under the Lua config: use `hl.dsp.focus({ workspace = N })`.
- Hyprland deletes an empty workspace as soon as you leave it, so `hyprctl workspaces` lists only the active one and those with windows.
- A standalone `qs -p` probe cannot reach the nested Hyprland, so read Quickshell's types in `/usr/lib/qt6/qml/Quickshell/Hyprland/_Ipc/` instead of probing.
