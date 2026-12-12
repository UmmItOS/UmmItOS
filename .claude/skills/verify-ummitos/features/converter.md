# Picture converter

Super+I opens a GTA-style wheel. Pictures dropped on it can be converted to one of eight formats, and a MISSION PASSED or FAILED banner reports the result.

## Sub-features

- `conv-open`: the wheel (`ummitos-convert`) shows eight slots clockwise from the top: PNG, JPG, WEBP, AVIF, GIF, BMP, TIFF, ICO. The hub reads "Drop pictures here" over "From a browser or a file manager"; while a drag hovers it reads "Let go to load" (only when not busy and no file is loaded; busy/loaded text takes priority), and with a file loaded the subtitle is the format's own line.
- `conv-pick`: Right, Down and Tab move the lit slot clockwise; Left, Up and Backtab move it back. PageUp and PageDown do not move the slot; they flip files (`Convert.flip`). Hovering a slot and the scroll wheel move it as well, but both are ignored while a conversion runs.
- `conv-drop`: a dropped file, or a web link (fetched into Downloads), fills the hub with its name; several files flip with PageUp and PageDown.
- `conv-run`: clicking a slot (which picks it, and converts at once when a picture is loaded), or pressing Return, Enter or Space after a drop, converts ("Converting 1 of N") and shows the banner for 4.5 s.

## How to get to it (user POV)

- Super+I, which calls `convert toggle`. Escape (same as `toggle`), or `convert close`, closes it, except while a conversion runs. In the result banner, `close` only hides the wheel (`shown` stays true via the result) and `toggle` clears the result and reopens the wheel instead of closing; Escape after that closes (see Gotchas).

## Driving it with verify-ummitos

Preconditions:

- `doctor.sh` is all `ok`.
- The wheel is closed.
- The pointer is parked on the hub with `.claude/skills/verify-ummitos/scripts/run.sh hyprctl dispatch 'hl.dsp.cursor.move({ x = 960, y = 540 })'`, so hover cannot move the lit slot.

Steps (proven 2026-11-04):

- **Open.** Run `timeout 5 .claude/skills/verify-ummitos/scripts/ipc.sh convert toggle`, then `.claude/skills/verify-ummitos/scripts/shot.sh conv-open`. Note which slot is lit.
- **Pick.** Run `.claude/skills/verify-ummitos/scripts/run.sh wtype -k Right`, then `.claude/skills/verify-ummitos/scripts/shot.sh conv-right`. The lit slot moves one step clockwise, for example PNG to JPG. Keys reach the wheel with no click. Then run `.claude/skills/verify-ummitos/scripts/run.sh wtype -k Tab`, `.claude/skills/verify-ummitos/scripts/run.sh wtype -k Left` and `.claude/skills/verify-ummitos/scripts/run.sh wtype -k Up` and take a shot: the net is one step back.
- **Close.** Run `.claude/skills/verify-ummitos/scripts/run.sh wtype -k Escape`. After about 1 s, `hyprctl -j layers` has no `ummitos-convert`.

## Gotchas

- Only the lit slot carries over between opens (it resets on a fresh shell load); loaded files and their index are cleared each time `toggle` opens the wheel. Always take a shot before the key, not only after.
- A drop needs a real Wayland drag, and `wtype` cannot drag. IPC offers only toggle and close. The ydotool + `qs -p` drag-source harness in the repo's `.claude/rules/shell-features.md` moves the user's real pointer, so `conv-drop` and `conv-run` are not provable with these helpers.
- The conversion itself can be proven outside the shell (2026-11-18): `script/misc/img-convert.sh jpg <dir>/a.png` with a dangling symlink at `<dir>/a.jpg` writes `a-1.jpg` and leaves the link's target uncreated, and a 3.8 KB PNG declaring 60000x60000 fails at once with "cache resources exhausted" (the `-limit` flags). Use a scratch HOME.
- `convert toggle` while a MISSION banner is up clears the banner and reopens the wheel with the picked slot kept (source: `Convert.qml` toggle). Not driven live.
