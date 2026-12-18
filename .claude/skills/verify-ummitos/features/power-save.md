# Power saving

## What it is

Below a battery level (Settings → Misc, 40% by default) and not charging, or above a temperature (70 °C by default), the shell has no animations, no frame counter, no audio spectrum and no blur. Code: `configs/quickshell/services/PowerSave.qml`, `Theme.calm`.

## Sub-features

- `ps-force`: `ipc.sh powersave force on|off|auto` and `ipc.sh powersave state`, which prints the times in use (`slide=0 fade=0 blur=0` when calm).
- `ps-system`: `run.sh gsettings set org.gnome.desktop.interface enable-animations false` only sets reduced-motion/calm (animations off); it does not do everything power-saving does — the FPS card and Cava/MicCava stop on `powerSaving` specifically, and Hyprland blur follows `PowerSave.active`, not reduced motion. `reset` undoes it. The automatic paths also need their preconditions: a present battery on UPower for the battery path, and a `k10temp|coretemp|amdgpu` temperature sensor for the heat path.
- `ps-setting`: the "Power saving" and "Power saving when hot" rows on the Misc page (page 10).
- `ps-blur`: `force on` turns Hyprland's blur off (`hyprctl getoption decoration:blur:enabled`), `auto` turns it back; killing qs with blur off is undone by the watchdog within about 4 s; a blur you had off stays off.

## How to get to it (user POV)

- Settings, Misc, Power saving. It turns on by itself below the level on battery.

## Driving it with verify-ummitos

Steps (proven 2026-12-09):

- **Force.** `ipc.sh powersave force on`, then `ipc.sh powersave state`: `calm`, `slide=0 fade=0 blur=0`. `force off`: `slide=500 fade=200 blur=40`.
- **Heat.** The stack reads the host's sensors. To see the automatic path, run a copy of the repo whose `powerSaveHot` default is below the host's temperature (`state` prints `temp=`), and delete the copy.
- **Real battery.** The stack reads the host's battery, which is above every level. To see the automatic path, run a copy of the repo whose `powerSaveBelow` list and default are raised above the host's percent, and delete the copy afterwards.

## Gotchas

- A screenshot takes longer than any animation here, so it cannot tell animated from calm: read `state`.
- Hyprland's own window animations are unchanged.
