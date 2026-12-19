# Wake cursor

## What it is

After waking, the shell has Hyprland place the pointer where it already is (`Wake.qml`: `settle` timer, `hyprctl cursorpos`, then `hl.dsp.cursor.move`). Hyprland does not update a cursor plane while its output is in DPMS off (`PointerManager.cpp`, `updateCursorBackend`), so the first frames after waking could show the old cursor beside the real one, most visibly on a mirrored second screen, until the pointer next moved or hid. This is inferred from the source; a real suspend was not driven.

## Driving it with verify-ummitos

- Put a `hyprctl` stub that logs its arguments first on `PATH` for `up.sh`, as in displays.md's failed-restore recipe.
- Warp the pointer (`run.sh hyprctl dispatch 'hl.dsp.cursor.move({ x = 700, y = 500 })'`), clear the log, run `ipc.sh wake play`, wait 4 s.
- Expect `cursorpos` about 1.5 s later, then `eval hl.dispatch(hl.dsp.cursor.move({ x = 700, y = 500 }))`, the pointer unchanged and no log errors (proven 2026-12-10).

## Gotchas

- The nested Hyprland has no hardware cursor planes, so the bug itself cannot show here; only the command is proven.
