# Battery screen

## What it is

Super+B opens a full-screen card that shows what used the battery and why. It reads `~/.local/state/ummitos/battery.db`, which `script/misc/battery-log.sh` fills once a minute. Code: `configs/quickshell/power/Power.qml` (the query) and `power/PowerWindow.qml` (the screen).

## Sub-features

- `batt-empty`: with no samples, the headline says "No battery use yet", the chart says "Not enough samples yet", Apps says "Nothing logged in this range" and every Why card shows "—".
- `batt-data`: with samples, the headline says "N% used" and "X h Y min on battery", the chart draws the charge curve, Apps lists up to 8 apps by share (`Theme.power.apps`; the query takes 12 but the screen shows 8) (with "estimated" for plugged-in minutes), and the Why cards fill in: brightness, asleep, average draw, Wi-Fi on, Bluetooth on, CPU and the power profile.
- `batt-range`: the Since unplug, Today, 7 days and All pills choose the range, and the screen reads again.

## How to get to it (user POV)

- Super+B, or `qs -c ummitos ipc call power toggle`. Escape or `power close` closes it.

## Driving it with verify-ummitos

The stack's shell creates `battery.db` in its fake HOME at start and logs a first sample at once (two rows after a minute on a laptop), so on a laptop the data state shows first and the empty state only on a host without a battery. For the data state, copy in the real database; it is read-only data and `down.sh` deletes the copy.

Steps (proven 2026-11-29, at 1920×1080):

- **Empty.** `ipc.sh power toggle`, wait 2 s, `shot.sh battery-empty`: "No battery use yet". `ipc.sh power close`.
- **Data.** `cp ~/.local/state/ummitos/battery.db "$($V/run.sh sh -c 'echo $HOME')/.local/state/ummitos/battery.db"`, then `ipc.sh power toggle`, wait 2 s, `shot.sh battery-data`: "N% used", the curve, the apps and the Why cards.
- **Range.** Click All with `run.sh hyprctl dispatch 'hl.dsp.cursor.move({ x = 1061, y = 102 })'` and `run.sh wlrctl pointer click left`, wait 2 s: the pill moves to All and the numbers change.

## Gotchas

- The query reaches `sqlite3` on stdin. Passed as an argument, sqlite 3.54 and later reject its `.print` separators, and only the first part comes back, which shows as the empty state over a full database.
- "N% used" is energy used over one full battery, so a range that spans more than one charge goes over 100% (All showed 3576%).
- The pills move when the headline is wider; the All position above is for the data state.
