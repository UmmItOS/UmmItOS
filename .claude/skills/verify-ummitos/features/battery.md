# Battery screen

## What it is

Super+B opens a centered sheet (max 1100 px wide, over a full-screen scrim) that shows what used the battery and why. It reads `battery.db` under the state dir (`$XDG_STATE_HOME/ummitos/`, defaulting to `~/.local/state/ummitos/`), which `script/misc/battery-log.sh` fills once a minute. Code: `configs/quickshell/power/Power.qml` (the query) and `power/PowerWindow.qml` (the screen).

## Sub-features

- `batt-empty`: with no samples, the headline says "No battery use yet", the chart says "Not enough samples yet", Apps says "Nothing logged in this range" and every Why card shows "—".
- `batt-data`: with samples, the headline says "N% used" and "X h Y min on battery", the chart draws the charge curve, Apps lists up to 8 apps by share (`Theme.power.apps`; the query takes 12 but the screen shows 8) (with "estimated" for plugged-in minutes), and the Why cards fill in: brightness, asleep, average draw, Wi-Fi on, Bluetooth on, CPU and the power profile.
- `batt-range`: the Since unplug, Today, 7 days and All pills choose the range, and the screen reads again.

## How to get to it (user POV)

- Super+B, or `qs -c ummitos ipc call power toggle`. Escape or `power close` closes it.

## Driving it with verify-ummitos

The stack's shell creates `battery.db` in its fake HOME at start, but the first `battery-log.sh` run only creates the tables and writes a snapshot; a sample row is inserted on the next 60 s run that has a previous snapshot and a readable battery. On a laptop the data state can still show first once that sample exists; the empty state shows on a fresh stack or a host without a battery. (The sheet also has a loading text, "X h Y min" only at 60+ minutes, a curve only with 2+ points, and an "estimated" share only with a usable regression.) For the data state, copy in the real database; it is read-only data and `down.sh` deletes the copy.

Steps (proven 2026-11-29, at 1920×1080):

- **Empty.** `ipc.sh power toggle`, wait 2 s, `shot.sh battery-empty`: "No battery use yet". `ipc.sh power close`.
- **Data.** `cp ~/.local/state/ummitos/battery.db "$($V/run.sh sh -c 'echo $HOME')/.local/state/ummitos/battery.db"`, then `ipc.sh power toggle`, wait 2 s, `shot.sh battery-data`: "N% used", the curve, the apps and the Why cards.
- **Range.** Click the centre of the All pill as seen in the `battery-data` shot (the segmented control is fixed-width at the card's top right; at 1920 wide All is roughly x 1090–1175, y 102 (live-measured 2026-12-12)), wait 2 s: the pill moves to All and the numbers change.

## Gotchas

- The query reaches `sqlite3` on stdin. Passed as an argument, sqlite 3.54 and later reject its `.print` separators, and only the first part comes back, which shows as the empty state over a full database.
- "N% used" is energy used over one full battery, so a range that spans more than one charge goes over 100% (All showed 3576%).
- The pills move when the headline is wider; the All position above is for the data state.
