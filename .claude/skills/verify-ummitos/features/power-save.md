# Power saving

## What it is

Below a battery level (Settings → Misc, 40% by default) and not charging, every animation of the shell is off. Code: `configs/quickshell/services/PowerSave.qml`, `Theme.calm`.

## Sub-features

- `ps-force`: `ipc.sh powersave force on|off|auto` and `ipc.sh powersave state`, which prints the times in use (`slide=0 fade=0 blur=0` when calm).
- `ps-system`: `run.sh gsettings set org.gnome.desktop.interface enable-animations false` does the same, and `reset` undoes it.
- `ps-setting`: the "Power saving" row on the Misc page (page 10), Off, 20%, 30%, 40%.

## How to get to it (user POV)

- Settings, Misc, Power saving. It turns on by itself below the level on battery.

## Driving it with verify-ummitos

Steps (proven 2026-12-09):

- **Force.** `ipc.sh powersave force on`, then `ipc.sh powersave state`: `calm`, `slide=0 fade=0 blur=0`. `force off`: `slide=500 fade=200 blur=40`.
- **Real battery.** The stack reads the host's battery, which is above every level. To see the automatic path, run a copy of the repo whose `powerSaveBelow` list and default are raised above the host's percent, and delete the copy afterwards.

## Gotchas

- A screenshot takes longer than any animation here, so it cannot tell animated from calm: read `state`.
- Hyprland's own window animations are unchanged.
