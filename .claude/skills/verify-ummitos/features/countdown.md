# Countdown card

## What it is

A desktop card (top right, in the widget column) that counts down to the next exam or deadline you added on Settings → Countdown, with a pager when there are several, and a notice a day, an hour and ten minutes before. Each item can carry an optional venue, shown under the date on the card. On by default; hidden while nothing is coming.

## Sub-features

- `cd-card`: with items in `countdown.conf` the card shows "Next up", the soonest title, the time left ("10d 15h 38m", "9m"), the date, and a venue line (place icon + venue) when the item has one; then a divider and "Item 1 of N" with arrows. With one item there is no pager.
- `cd-pager`: the arrows go to the next or previous item and wrap round; the title and time change with a short slide and fade.
- `cd-add`: Settings → Countdown, a name and "2026-12-12 09:00", an optional venue, Enter or Add. An empty name, an unreal date or one in the past shows its message in the warning colour. A good one clears the fields and the list and card update.
- `cd-remove`: Remove on a row takes it out of the list, the file and the card.
- `cd-edit`: Edit on a row fills the fields, Save replaces that item in the list, the file and the card (which also shows its date and time), Cancel puts the page back to adding. With the 1920×1080 seed, Edit on the first row is at (730, 433) and the Save button at (870, 367) (measured 2026-12-12, with the venue field present). Edit also fills the venue field.
- `cd-export`: Export in the Add row writes every item as a VEVENT to `ummitos-countdown.ics` in Downloads (`XDG_DOWNLOAD_DIR`, else `~/Downloads`), with the venue as LOCATION when there is one. Import that file into Proton Calendar or Google Calendar to share the items there.
- `cd-import`: Import reads that same file from Downloads. Future events are added unless an item with the same time and title is already there (the existing one wins and is counted as a skipped duplicate); past events are dropped. The counts, or a not-found message, show in the warning line. Times are taken as local wall time (a trailing `Z` or `TZID` is ignored; a DATE is midnight).
- `cd-notice`: when an item reaches 1 day, 1 hour or 10 minutes before it, one notice from "Countdown" ("In 10 minutes", the title and its time). The 10-minute one is critical. Nothing is said at start, so an item already inside a lead gets no notice for it.
- `cd-switch`: the desktop menu's "Countdown card" and the page's "Show on desktop" hide and show the card (`countdown=` in `desktop.conf`).

## How to get to it (user POV)

- Settings (the gear beside the power button) → Countdown. The desktop card is top right.

## Driving it with verify-ummitos

Times are written to the minute, so a notice test needs an item at the next minute plus 10 minutes (a lead lands within a minute of adding it).

- **Seed.** In the stack's fake HOME write `.config/ummitos/countdown.conf` lines such as `2026-12-12T16:38<TAB>3810 server exam` (an optional third tab-separated field is the venue: `...<TAB>3810 server exam<TAB>Hall A`), restart the stack's shell with the command from `up.sh` (it reads `desktop.conf` and the file once), and wait 20 s (the tick is `Theme.countdown.tick`, 20000 ms). The card shows after the first tick.
- **Add** (proven 2026-12-02, venue field added and re-proven 2026-12-12, at 1920×1080). `ipc.sh settings toggle`, `ipc.sh settings page 11`. Click the Name field (755, 210), type, click the Date field (755, 267), select all and type `YYYY-MM-DD HH:MM`, press Return, optionally click the Venue field (755, 316) and type a place. Add is at (873, 367). With the stack's "Health check" toast up, the card sits lower, so crop below it.
- **Notice.** Add an item at `floor(now to the minute) + 11 minutes`; within a minute the toast "In 10 minutes" shows.
- **Export.** Click Export in the Add row, then read the fake HOME's `Downloads/ummitos-countdown.ics`: `BEGIN:VCALENDAR`, one VEVENT per item, `LOCATION:` only where a venue was set.
- **Import.** Write an ICS file named exactly `ummitos-countdown.ics` into the fake HOME's Downloads (this is what Proton or Google must produce and be renamed to), then click Import with no restart needed. A duplicate time+title is skipped (the existing entry, venue included, wins), a past event is dropped, and the line reads "Imported N, skipped M duplicate(s)." Removing the file first, Import instead reads the not-found message.

## Gotchas

- The page order follows `Settings.order`, not the index: Countdown is index 11 (Agent, index 12, is the last page) but sits after Screenshots in the sidebar.
- The file is read once at start; edit it only while the shell is stopped, or add through the page.
