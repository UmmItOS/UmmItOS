# UmmItOS shell verification map

This is the maintained source for verifying the user-facing behaviour of the UmmItOS Quickshell shell. Read this index first, then use the matching feature file as the recipe.

## Baseline preconditions

- Start the isolated stack with `.claude/skills/verify-ummitos/scripts/up.sh`.
- `.claude/skills/verify-ummitos/scripts/doctor.sh` prints only `ok` lines.
- The stack begins empty: a fake HOME with no wallpapers, no `~/script` and no saved state. Features that need either say how to seed them. There is no PipeWire, no BlueZ and no real network identity.
- Never drive the live `qs -c ummitos`. Every command goes through `ipc.sh`, `run.sh` or `shot.sh`.

## Driving conventions

- Open surfaces the way a keybind does, through IPC (see `configs/hypr/hyprland/shortcuts.lua`). Type with `run.sh wtype`.
- Close each surface after a journey (Escape or its IPC close), so the next journey starts from the baseline.
- Wrap any call that can wait in `timeout`.
- Wait about 8 s after `up.sh` for the start-up health check. Its "Health check: 1 to look at" toast is critical, so it stays top right until dismissed; do not wait for it to expire. Park the pointer at 960,540 before driving surfaces that light up on hover.
- Drive the lock last: nothing in the stack can unlock it, so `down.sh` ends that journey.

## Proof and skip reporting

- Take a screenshot with `shot.sh <feature>-<step>` before and after each action, and record the feature ID with it.
- Check `$STACK/qs.out` for new `ERROR`/`WARN` lines after the journey.
- Report features that need audio, Bluetooth or real network as not verifiable in this stack. Do not prove them through a different path.

## Features

| File | Feature | Proven in this stack |
|---|---|---|
| [notifications.md](notifications.md) | Toasts, panel, clear, DND | yes (2026-12-12) |
| [launcher.md](launcher.md) | App launcher and clipboard manager | yes (2026-12-12) |
| [dashboard.md](dashboard.md) | Dashboard, System and Workspaces tabs | yes (2026-12-12) |
| [converter.md](converter.md) | Picture converter wheel (open, pick, close; drop not drivable) | partly (2026-12-12) |
| [scan.md](scan.md) | QR scanner: find, detail and the non-ASCII re-read (Open not driven) | yes (2026-12-12) |
| [battery.md](battery.md) | Battery screen: empty state, real data, range pills | yes (2026-12-12) |
| [fps.md](fps.md) | FPS counter: on, off, saved | yes (2026-12-12) |
| [displays.md](displays.md) | Display chooser: modes, auto-revert, watchdog, desktop right-click | yes (2026-12-12) |
| [desktop-menu.md](desktop-menu.md) | Desktop right-click menu: actions, show-on-desktop switches, keyboard | yes (2026-12-12) |
| [weather.md](weather.md) | Weather card and the widget column: place, forecast, cards closing up when one hides (needs network) | yes (2026-12-12) |
| [media.md](media.md) | Now playing card: show, switch, scrolling title with faded edges, cover without a frame, progress (needs a fake MPRIS player) | yes (2026-12-12) |
| [switcher.md](switcher.md) | Alt+Tab strip and the overview grid, the key table | yes (2026-12-12) |
| [workspace-tidy.md](workspace-tidy.md) | The bar button that renumbers workspaces 1, 2, 3 and leaves an empty one | yes (2026-12-12) |
| [wake-cursor.md](wake-cursor.md) | The pointer is placed again after waking, to clear a stale cursor plane | command only (2026-12-10) |
| [power-save.md](power-save.md) | Power saving: animations off on a low battery, IPC and system setting, the Misc row | yes (2026-12-12) |
| [claude-ds.md](claude-ds.md) | Settings, Agent: key, address, model dropdowns, effort and compact window for `claude-ds` | yes (2026-12-12) |
| [claude-usage.md](claude-usage.md) | Claude Code usage card: install and removal of the status line, 5-hour and weekly bars, reset estimate | yes (2026-12-12) |
| [countdown.md](countdown.md) | Countdown card: next exam or deadline, pager, Settings page, notices at 1 day, 1 hour and 10 minutes | yes (2026-12-12) |
| [deepseek.md](deepseek.md) | DeepSeek balance card: switch, key field in Settings, refresh interval, CNY or USD, too low, refused, remove (needs a stub `curl`) | yes (2026-12-12) |
| [wallpaper.md](wallpaper.md) | Wallpaper pickers: Alt+W carousel and the right-click drawer (chips, preview, set, shuffle) | yes (2026-12-12) |
| [heavy-process.md](heavy-process.md) | Heavy process warning on the bar (CPU proven; GPU not drivable here) | partly (2026-12-12) |
| [lock.md](lock.md) | Lock screen: preview, engage, one wrong password, lock.sh with the shell down (unlock and the music spectrum not drivable). Drive last. | yes (2026-12-12) |
| [record.md](record.md) | Screen recording dialog and its settings (the portal recording needs PipeWire) | partly (2026-12-12) |
| [bluetooth.md](bluetooth.md) | Bluetooth pairing dialog through a fake bluetoothctl: real question, spoof, answer | yes (2026-12-12) |
| [install-e2e.md](install-e2e.md) | Official Arch ISO in a QEMU/UEFI VM: `vm.sh install` (about 2 minutes) and `vm.sh install luks` (full encryption, about 3 minutes), then boot; the live ISO with `vm.sh live` | yes (2026-12-10) |
