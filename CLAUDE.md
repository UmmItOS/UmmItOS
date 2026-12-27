# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

UmmItOS is Arch Linux plus Hyprland, shipped as a bash installer and a dotfiles bundle. It is billed as the "first Hong Kong Linux distribution", but the OS underneath is Arch; this repo is the installer and the config bundle ([UmmItOS/UmmItOS](https://github.com/UmmItOS/UmmItOS)). It has two halves:

- **Installer** (bash): `setup.sh` → `install-menu.sh` (the TUI, the only entry point) → `install/*.sh`, with shared helpers in `lib/common.sh` (`is_laptop`, `has_amdgpu`, `has_intelgpu`, `enable_bluetooth`, `prompt_yna`, `backup_file`, and so on).
- **Desktop shell**: `configs/quickshell/`, a QML application for Quickshell 0.3.2. It draws the bar (its tool cluster folds behind a » toggle at the start of the pill, kept by the `Toolbox` singleton across restarts), notifications, wallpaper and its picker, the launcher and clipboard, the dashboard, the session menu, the volume/brightness OSD (which also shows each input method switch: fcitx5's glyph, 速 or A, the moment the key is pressed), the Wi-Fi, Bluetooth, audio and accent flyouts, an Alt+Tab switcher, a keybind cheat sheet, the screenshot tool, the screen recording dialog, a lecture pen (Super+D: draw and zoom over a frozen screen), a QR scanner (Super+Shift+Q or the bar's scan button: finds every code on screen with `zbarimg`, opens web links in the default browser, joins Wi-Fi codes, copies the rest), a picture converter (Super+I: GTA V's weapon wheel with eight formats for weapons; drop pictures on it, click a slot, and a "MISSION PASSED" banner follows), the lock screen, a settings panel (the gear beside the power button: recording options, recordings, the packages the installer would add that are missing, pending updates with the UmmItOS release that is live and whether a newer one is out, Agent (what `claude-ds` and `claude-glm` run Claude Code with), Cache (finds pacman, paru, docker, npm and other caches, and empties the ticked ones in a kitty window that asks for the sudo password), About; it replaces the GTK `ummit-settings` app), an SAO menu (Super+M, or drag down from a strip on the left edge: Sword Art Online's round buttons for a Profile card with HP = battery and MP = RAM, Party, Items, Message, a Skills card listing the Claude Code agent skills, Option and the ○/× Logout dialog; its palette and Rationale font live in `Theme.sao`, apart from the shell's look on purpose), copy notices, a charging ripple, desktop widgets (a wttr.in weather card, a now-playing card, a next-up countdown card (an exam or deadline you add in Settings → Countdown, with a notice a day, an hour and ten minutes before), a Claude Code usage card (off until switched on; fed by Claude Code's own status line, so it asks nothing of anyone), an Antigravity usage card (off until switched on; runs `agy usage` every five minutes) and a DeepSeek balance card (off until switched on; you paste your key and pick CNY or USD in Settings → Misc) on the Bottom layer, under the windows, stacked top-right in a column (a second one starts to its left when the screen is too short) that dodges the notifications so none overflows or is covered; the desktop right-click menu toggles each) and a joke grey "Activate Linux" reminder in the bottom-right corner (`desktop/ActivateLinux.qml`, click-through, in a namespace outside the `ummitos-*` blur rule; Settings → Misc turns it off, saved in `~/.config/ummitos/desktop.conf`) and an FPS counter, off by default, top-left on the Bottom layer with the weather card, under the windows (`desktop/FpsMeter.qml`; Settings → Misc, or `ipc call fps toggle` / `ipc call fps set 1|0`, like cl_showfps). A right-click on the empty desktop opens a menu (`background/DesktopMenu.qml`): Displays…, Wallpaper…, Settings, and "Show on desktop" switches for those widgets; Displays… (or Super+P) is a Win+P-style chooser (`displays/`: this screen only, duplicate, extend, second screen only) that changes monitors at runtime only and reverts after 15 s unless kept, with a detached watchdog that reverts even if the shell dies. It replaced waybar, swaync, rofi, wlogout, swww, hyprshot and hyprlock. hypridle is still separate (`configs/hypr/`) and locks through the shell's IPC.

## Before you build

Adding a feature starts by loading `/poteto-mode` and following its Feature playbook; a fix or a small change does not need it. Every feature, fix or change goes through the checklist: programming reviewed with `/qt-qml` (and `/qt-qml-review` before commit), UI and UX checked with motion included, and nothing is done until it is checked on screen.

@DOCS/CHECKLIST.md

## Commands

```sh
./install-menu.sh                 # TUI installer: packages → oh-my-zsh → configs → display manager
./post-install.sh --start-config  # Per-user tuning after reboot; needs a Hyprland session + jq
shellcheck install-menu.sh post-install.sh setup.sh install/*.sh lib/*.sh script/**/*.sh

qs -c ummitos -d                  # Run the shell daemonised (autostart.lua starts it at login)
~/script/misc/restart-shell.sh    # Restart it: stops the running one first, refuses while the screen is locked
qs -c ummitos ipc show            # List every IPC target and function
qs -c ummitos ipc call <target> <fn>
qs log -c ummitos                 # The running instance's log; reloads, warnings, errors

V=.claude/skills/verify-ummitos/scripts
$V/up.sh && $V/doctor.sh          # The shell from this checkout in an isolated nested Hyprland
$V/ipc.sh <target> <fn>           # Drive it; $V/shot.sh <name> for a screenshot; $V/down.sh to tear down
node $V/check-scan.mjs            # The QR panel's host against WHATWG URL parsing
node $V/check-notice-links.mjs    # Notification bodies: generated links and tags, none unsafe; takes a revision to test old code
node $V/check-fixes.mjs           # Properties past fixes restored; each must hold now and fail on the code before its fix
$V/check-scripts.sh               # The same for scripts: microphone check, picture converter, recorder, siren, clipboard, config copy, ~/script links and the automatic lock switch
$V/check-installer.sh             # Installer prompts, the Oh My Zsh download and the greetd switch, on stubs and a scratch root
$V/vm.sh install luks              # Full encryption, end to end in the QEMU VM: GRUB and disk passphrase, then boot (about 30 min; see features/install-e2e.md)
$V/check-iso.sh                   # The live ISO profile: no installer, every package and AUR build, the copy list equal to copy-config.sh (static, no Docker)
$V/check-release.sh               # release.sh: scratch installs updated from release to release: edits kept, a broken shell undone, killed half way, offline, locked
node $V/check-deepseek.mjs        # The DeepSeek balance history: spent() and merged() on random readings
node $V/check-agy.mjs             # The Antigravity usage card: reading agy usage, empty and reset windows
node $V/check-countdown.mjs       # The countdown card: parsing, formatting and which notices a tick sends
$V/check-claude.sh && node $V/check-claude.mjs  # The Claude usage card: the status line script, install, and what it shows
$V/check-claude-quiet.sh          # That card runs nothing on its own: no claude, no polling (strace, about 3 min)
$V/check-claude-ds.sh && node $V/check-claude-ds.mjs  # claude-ds: its config file, what Settings → Agent writes and what reaches claude
$V/check-cache.sh                 # Settings → Cache: what cache.sh finds and empties, on a scratch HOME and stub sudo, docker, paccache
$V/check-hypr-workspaces.sh      # The workspace rule in the nested Hyprland: two per workspace, or one each, even when the focus is elsewhere (about 3 min)
node $V/check-hypr-rules.mjs       # Settings tells a current windowrules.lua from an older one (the switch's warning)
$V/check-test-gate.sh             # The release commit needs passing /iso-test and /archinstall-test records on the current files (scratch repo, no VM)
$V/check-hook-zsh.sh              # The hook refuses a command zsh reads differently from bash ("$c:path"), and lets its look-alikes through
node $V/check-switcher.mjs         # Alt+Tab: its key table (never stays open once Alt is up), the strip's centring and fade
node $V/check-cheatsheet.mjs      # The cheat sheet: release binds hidden, the ring in Hyprland's border colours, neutral titles
node $V/check-archinstall-config.mjs  # The archinstall config: only keys archinstall 4.5 reads, nothing private (disk, user, password)
node $V/check-lock-clock.mjs        # The lock's clock is read again on waking (a suspend leaves it showing the old minute)
node $V/check-workspace-tidy.mjs   # The bar's tidy-workspaces button: its renumbering plan, its Lua, and that it has no hotkey
node $V/check-doctor-docker.mjs  # The health check warns about a Docker health check every few seconds, on a stub docker
node $V/check-powersave.mjs     # Power saving: when it turns on (battery, heat), what it stops, and no wait, division or loop breaks at 0
python3 $V/check-update.py        # The updater in a pseudo-terminal with a stub paru: AUR picks, auto-yes, scrolling (about 2 min)
python3 .claude/hooks/lint.py     # The repeated mistakes below, as checks; runs before every agent `git commit`
.claude/lsp/setup.sh               # Claude Code's language servers for QML and Bash (once, then /reload-plugins)
```

There is no test suite, no lint config and no CI, except the review bot (`.github/workflows/review-bot.yml`): it shows the `/review-pr` verdict as a `review-pr` check once a member comments LGTM or OK, and uses only the workflow's own token. `check-review-bot.sh` tests its script offline. Verification means running `shellcheck` and the shell, then reading its log and taking screenshots. The scripted tests are the `check-*` scripts above. The `.mjs` ones use `lift.mjs` to take functions out of the QML and run them in node, which accepts more than Qt's JS engine, so they do not replace running the shell. `/usr/lib/qt6/bin/qmllint -I /usr/lib/qt6/qml -I configs/quickshell <files>` finds unused imports and unqualified ids, but its hundreds of "member not found" warnings on `Theme.spacing.*` and friends are false: the token groups are plain `QtObject`s it cannot see into.

**Never start a second `qs -c ummitos` while one is running**, not even with `timeout` as a syntax check. When it exits, it takes the running instance down with it. To check a change on screen without touching the live session, use the `verify-ummitos` skill (`.claude/skills/verify-ummitos/SKILL.md`). It runs `qs -c ummitos-test` inside a nested Hyprland with its own D-Bus, runtime directory and fake HOME, on a headless output, and its `features/` folder holds a tested recipe per feature. For a single component, run a standalone file with `qs -p file.qml`.

## Where the rest lives

Each part of the repo has its own rule file in `.claude/rules/`. Claude Code loads one when you work on the files its `paths:` names; `versions.md` has no paths, so it is always loaded. Other agents: read the file for the area you touch.

| File | Covers | Loads for |
|---|---|---|
| [installer.md](.claude/rules/installer.md) | Layout and flow, the greetd login screen, package lists, config copy, `post-install.sh`, the two entry points | `setup.sh`, `install*.sh`, `post-install.sh`, `install/`, `lib/`, `configs/greeter/` |
| [hyprland.md](.claude/rules/hyprland.md) | The Lua config, binds, checking a change | `configs/hypr/` |
| [shell.md](.claude/rules/shell.md) | Development loop, structure, input, design system, debugging state | `configs/quickshell/`, `configs/greeter/`, `script/` |
| [shell-features.md](.claude/rules/shell-features.md) | Screenshots, gallery, health check, security notices, wipe, switcher, lock screen, converter | same as shell.md |
| [qml-traps.md](.claude/rules/qml-traps.md) | Traps found the hard way | `configs/quickshell/`, `configs/greeter/` |
| [iso.md](.claude/rules/iso.md) | Keeping the live ISO in step with the repo: its inputs, the rebuild, the `sync-iso` skill | `iso/`, `configs/`, `script/`, `iso/wallpaper/`, `install/packages_main`, `install/copy-config.sh` |
| [versions.md](.claude/rules/versions.md) | When to cut a patch, minor or major | always |

The checklist stays in [DOCS/CHECKLIST.md](DOCS/CHECKLIST.md) (imported above). The procedures are project skills: `/release` ([.claude/skills/release/](.claude/skills/release/SKILL.md)) cuts a version, `/full-review` ([.claude/skills/full-review/](.claude/skills/full-review/SKILL.md)) runs the five-lens review, and `verify-ummitos` checks a change on screen. The live ISO (`iso/`, built with `iso/build.sh` in Docker; see [iso/README.md](iso/README.md)) lets people try the desktop and carries no installer. After a change to anything it ships, `/sync-iso` ([.claude/skills/sync-iso/](.claude/skills/sync-iso/SKILL.md)) rebuilds it and checks the image against the repo. Past issues with a write-up: [DOCS/RECORDING-FREEZE.md](DOCS/RECORDING-FREEZE.md) (a long wl-screenrec recording froze Hyprland when it stopped; fixed by moving to gpu-screen-recorder).

## Rules and what enforces them

Each rule here was broken at least twice. `.claude/hooks/lint.py` runs as a PreToolUse hook (`.claude/settings.json`) before any `git commit` an agent runs in this repo and blocks it with the file, line and the fix. There is no CI, so the hook and the command above are the only gate. An exception goes on the offending line: `lint-allow(<check>): <reason>; until YYYY-MM-DD; approved by <name>`, and fails again once the date passes.

| Rule | Enforced by |
|---|---|
| A comment is one short line, only for a why the code cannot show | `lint.py` check `comments`, on new lines only (17 older blocks remain) |
| Every literal `I18n.t()` key is in every language file | `lint.py` check `i18n` |
| Sizes, spacing, radii and durations are `Theme` tokens, not numbers | `lint.py` check `tokens` |
| Stop a process in the verify stack by name, never by matching a command line (it matched the agent's own shell three times) | `scripts/stop.sh` is the one way; `lint.py` check `kill` rejects `pkill` or `pgrep` with `-f` in recipes and rules, and the hook refuses them in any Bash command (`check-hook-zsh.sh`) |
| Never commit to or push `master`: work on a branch and open a pull request | `lint.py` hook blocks `git commit` on `master` and any `git push` to it |
| A linked machine runs the repo's scripts, never an old copy in `~/script` | `doctor.sh --fix scripts` links them; the start-up health check fails on a script that differs; `check-scripts.sh` tests both |
| Commands you run are read by **zsh**, the login shell here, not bash: `"$c:path"` is a history modifier (write `"${c}:path"`), and a glob that matches nothing is an error (`find`, or `setopt nonomatch` first). Repo scripts keep their `#!/usr/bin/env bash` and are unaffected | the `lint.py` hook refuses `$name:letter` in any Bash command (`check-hook-zsh.sh`); the glob case is judgment |
| Read code with the LSP tool (`qml-lsp`, `bash-lsp`: symbols, definitions, references, diagnostics) before `grep` or `cat`; change files with Edit or Write, never a heredoc, `cat > file` or an inline Python patch (they cost tokens and skip the diff). A PR body goes in a file (`gh pr create --body-file`) | judgment; asked three times; `.claude/lsp/setup.sh` installs the servers, and where the LSP tool is deferred, load it first with `ToolSearch select:LSP` |
| Stage files one by one: `git status --short`, then `git add <file>` for each. Never `git add -A`, `--all` or `.` (it put a `.pyc` into a pull request) | the `lint.py` hook refuses them in any Bash command (`check-hook-zsh.sh`); `git commit -am` stays allowed, the release skill uses it |
| Never start a second `qs -c ummitos` | the verify stack runs `qs -c ummitos-test`; otherwise this rule |
| Hyprland's look (animations, borders, the cursor trail) is the owner's choice | judgment; five reverts so far |
| A new feature starts with `/poteto-mode`; every change is checked on screen | judgment; `verify-ummitos` |
| A change to something the live ISO ships is synced into the ISO before release | judgment; `/sync-iso` rebuilds the ISO and `sync-check.sh` checks the image against the repo; `check-iso.sh` keeps the copy list equal to `copy-config.sh` |
| The live ISO from HEAD is tested as a whole before it is published or a release is cut | `/iso-test` (`.claude/skills/iso-test/`): the build, the image, what `iso/README.md` promises, BIOS and UEFI boot, and a live session over serial; any FAIL line blocks the release. The hook refuses the commit that stages `VERSION` until a full run passed on the current ISO inputs (see the next row) |
| The install path is tested (`/archinstall-test`: static, standard and luks, all passing), and `/maintain-iso-test` and `/maintain-archinstall` each ended `clean`, before a release is cut | each test run writes `result.json` beside its `report.txt` in `iso/out/` (git-ignored); the maintain skills write theirs with `testgate.py maintained` as their last step (no script runs them, so that record is the agent's own word). `lint.py` refuses a commit that changes `VERSION` unless a passing record matches a hash of that test's input files (`testgate.py`), in this checkout or any worktree. `--skip-boot` and `--iso` runs record nothing. A tag or a commit the owner makes in their own terminal is not gated; `check-test-gate.sh` tests it |
| Asked to "test" (a change, a pull request, a release), run all four: `/iso-test`, `/archinstall-test --all`, `/maintain-iso-test` and `/maintain-archinstall`, in that order, through `/full-test` (`.claude/skills/full-test/`). Skip one only when none of its input files changed, and say so | judgment; asked after I ran only `--static`; the release gate in the rows above is the backstop |

## Hard rules

- Arch Linux only. `install-menu.sh` gates on `/etc/arch-release`.
- Use `paru` in new install code, never `pacman` directly; the one exception is installing `git` and `base-devel` before paru exists (`check_paru` in `lib/common.sh` and `setup.sh`). NVIDIA is unsupported, and GPU packages are for AMD and Intel only.
- Never run or assume root. `install-menu.sh` rejects EUID 0.
- The brand images (`configs/quickshell/resources`, `UmmItOS/resources`, the About page's icon) are a git submodule. Clone with `--recursive`, or run `git submodule update --init`.
- Installer scripts run from the repo root and use relative paths (`./install/...`).
- The helpers in `script/` write `.log` files, so read those rather than relying on notifications alone.
- Every change goes on a branch and lands through a pull request; nobody commits to or pushes `master` directly.
- Conventional Commits are required, for example `fix(battery-display): disable test mode in battery display script`. PRs need the "Tested on my system" checkbox ticked.
