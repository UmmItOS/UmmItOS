---
name: sync-config
description: Bring the person's running desktop shell in line with this checkout. Copies the files of configs/quickshell that differ into ~/.config/quickshell/ummitos after a backup, restarts the shell and reads its log. Use when the user says sync, sync my shell, preview it on my desktop, or types /sync-config, and after a merge that changed configs/quickshell.
---

# Sync the running shell

`qs -c ummitos` reads `~/.config/quickshell/ummitos`. On a machine set up by `copy-config.sh` that is a copy, not a link to the repo, so a merged change reaches the desktop only after this sync. Hyprland, kitty, `.zshrc` and the other dotfiles are the person's own and are never touched here.

## Run it

```sh
.claude/skills/sync-config/scripts/sync-config.sh --check   # list what differs, change nothing
.claude/skills/sync-config/scripts/sync-config.sh           # back up, copy, restart, read the log
```

The script says which branch it copies from and how many files are uncommitted. Copy from `master` after a merge; copy from a branch only when the person asked to preview that branch, and say so.

## What it does

1. Compares every file under `configs/quickshell` with the running copy and lists the ones that differ. Nothing differs: it says so and stops. The running copy is a link to the checkout: it says so and stops.
2. Backs the whole running copy up to `~/.local/state/ummitos/sync-backup/<time>.tar.gz`. To undo: `tar -C ~/.config/quickshell -xzf <that file>`.
3. Copies only the differing files. It never deletes a file in the running copy (the person's `*.bak.*` files stay).
4. Runs `~/script/misc/restart-shell.sh` (never a second `qs -c ummitos`, which would take the running one down), then prints the last `Configuration Loaded` and any `ERROR` from `qs log -c ummitos`.

## Reading the result

- A fresh `Configuration Loaded` and no new `ERROR`: it is live. Prove it with a call the new code answers, for example `qs -c ummitos ipc show | grep <function>`.
- The restart refuses while the screen is locked. Unlock, then run the restart script by hand: the files are already copied.
- **A Quickshell crash during the restart can happen.** On 2026-12-19 the old shell crashed while stopping (`wl_proxy_marshal` under `QObject::~QObject`, a teardown in libwayland) and Quickshell restarted itself, loading the new files; `restart-shell.sh` reported "did not stop within 5 s". The new code was live and the setting worked. The report is `~/.cache/quickshell/crashes/report.txt`. Say it plainly when it happens.

## Limits

- It syncs `configs/quickshell` only. Other dotfiles go through `install/copy-config.sh`, which asks before it overwrites. The Hyprland config is never overwritten (see CLAUDE.md).
- A restart makes the bar and the desktop cards flicker for a moment and resets what the shell keeps only in memory.
- It does not touch `~/script`: `doctor.sh --fix scripts` is the way for that.
- The live ISO is a different sync: `/sync-iso`.
