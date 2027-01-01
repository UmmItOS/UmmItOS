---
paths:
  - "setup.sh"
  - "install-menu.sh"
  - "post-install.sh"
  - "install/**"
  - "lib/**"
  - "configs/greeter/**"
  - "script/misc/_tui.sh"
---

# The installer

## Layout and flow

| Path | Purpose |
|------|---------|
| `setup.sh` | Bootstrap: installs `git`/`paru` if missing, clones the newest release (never `master`), runs `install-menu.sh` |
| `install/` | Installer sub-steps and plain-text package lists |
| `lib/` | Shared bash library (`common.sh`, `display-utils.sh`) |
| `configs/` | Dotfiles copied to `~/.config/` (and `configs/.zshrc` to `~/.zshrc`) |
| `script/` | Helpers for cliphist, the idle lock, hyprpicker, updates and screen recording; copied to `~/script` |
| `iso/wallpaper/` | The shipped default picture, copied to `~/.wallpaper` |

The order matters: `setup.sh` → `install-menu.sh` → `install/install-packages.sh` → `install/oh-my-zsh.sh` → `install/copy-config.sh` → `install/setup-dm.sh` → reboot → `post-install.sh --start-config`.

That last one also offers the BlackArch pentest set, off by default: `install/blackarch.sh` adds the repository with the pinned `strap.sh` and installs `blackarch-officials`.

## Login screen (greetd)

`install/setup-dm.sh` replaces GDM with greetd. greetd runs `cage -s -- qs -p /usr/share/ummitos/greeter` as the `greeter` user: `configs/greeter/` (copied there with `cp -rL`; its `Theme.qml`, `MaterialIcon.qml` and `avatar.webp` are symlinks into the shell, so the look has one source). The greeter cannot read `~`, so the shell's `services/GreeterSync.qml` copies the wallpaper and accent into `/var/lib/ummitos-greeter` (owned by the user) whenever they change. Its home is `/`, so the greetd command points `XDG_*_HOME` at `/var/cache/ummitos-greeter` (owned by `greeter`, mode 700; never `/tmp`, where another account could plant compiled QML first), and sets `QT_WAYLAND_DISABLE_WINDOWDECORATION=1` because cage draws no title bars. `UMMITOS_GREETER_SESSION` swaps the session it launches, for testing a login without starting a second Hyprland. `qs -p configs/greeter` previews it in a session (no greetd, so it cannot log in).

## Package lists

Each list is plain text, one `repo/pkgname` per line, and the installer reads it into an array.

- `install/packages_main`: core desktop packages (Arch repos and AUR).
- `install/packages_gpu` (AMD) and `install/packages_gpu_intel`: each is installed when its driver is loaded (`amdgpu`, or `i915` or `xe`), and both on a machine with both. NVIDIA is unsupported: it prints a warning and the other GPUs still get their drivers. `archinstall` merges only `packages_gpu`; an Intel machine gets its drivers at the first boot, when the installer runs.
- `install/packages_laptop`: `brightnessctl`, installed only when a battery is detected.

SF Pro is `apple-fonts` from our own `[ummitos]` repository ([pacman-repo](https://github.com/UmmItOS/pacman-repo)), which `install_sf_pro` adds to `/etc/pacman.conf`. The package downloads the fonts from Apple in its install scriptlet, so never list it in `packages_main`: the ISO reads that file, and the image must not carry Apple's fonts.

## Config copy

`install/copy-config.sh` copies with `cp -rv`, **prompts before overwriting**, and runs `chsh -s /usr/bin/zsh`.

## Editor

Neovim is the default editor, with NvChad: `configs/nvim` is NvChad's `starter` (public domain, files copied from its repo, not a clone) and the installer copies it to `~/.config/nvim`. Its `init.lua` fetches lazy.nvim and NvChad's `v2.5` branch on the first `nvim` launch, so `prefetch_nvim_plugins` in `copy-config.sh` runs `nvim --headless "+Lazy! sync" +qa` right after the copy (only on our own copy, never fatal, log in `~/.cache/ummitos-nvim-sync.log`). Offline, the first launch does it. The live ISO has no installer, so its first launch always downloads. `EDITOR` and `VISUAL` are `nvim` in `configs/.zshrc` and `configs/hypr/hyprland/env.lua`. `ripgrep` is in `packages_main` because Telescope's live grep needs it. Check a change with an isolated `HOME` and `XDG_*_HOME` and `nvim --headless "+Lazy! sync" +qa`, never on the real `~/.config/nvim`.

## post-install.sh

It must run inside a Hyprland session (it calls `hyprctl`) and needs `jq`. Before editing a file, it writes a `.bak.YYYYMMDD-HHMMSS` backup. It edits these by position or pattern, so moving these lines breaks it:

- `~/.config/hypr/hyprland.lua`: the first `hl.monitor(…)` line. Keep it on one line.
- `~/.config/hypr/hyprland/env.lua`: the `hl.env("HYPRSHOT_DIR", …)` line. Keep it on one line.

The "Input method" step copies `configs/fcitx5` (profile, `conf/classicui.conf`, the `ummitos` theme) to `~/.config/fcitx5` and `~/.local/share/fcitx5/themes`, and needs `fcitx5-table-extra` (the profile uses `quick-classic`). `copy-config.sh` does not copy fcitx5. It restarts a running fcitx5 (`fcitx5 -r -d`), because `fcitx5-remote -r` keeps the old popup theme.

## One installer entry point

`install-menu.sh` calls `run_installer` in `lib/install-flow.sh`: a colourful terminal checklist of steps (`step_main`, `step_gpu`, `step_laptop`, `step_omz`, `step_dots`, `step_dm`), each run in turn on the normal screen (they ask questions), then a results screen. There is no CLI mode. The screens are `script/misc/_tui.sh`, the same library `script/misc/update.sh` and `post-install.sh` use, so a change to the look is made once. A failed step skips the rest (`stop_on_fail`), since a login screen without its packages would lock you out. `install/install-packages.sh` still only runs `install_all_packages` when executed directly; the flow calls its functions. Change package handling there only.

**Test an installer with `UMMITOS_DRY_RUN=1`**: `tui_run` prints each step's name and runs nothing. `post-install.sh` has no dry run: test it with a fake `HOME` and a stub `hyprctl` first in `PATH`. Never run a real step on the machine you are working on to see what it does.

## Unattended mode

`UMMITOS_UNATTENDED=1 ./install-menu.sh` runs with no terminal and no question, for a first-boot systemd unit. `run_installer` still refuses root and non-Arch, needs `sudo -n true` to work (passwordless sudo, or it fails at once instead of hanging), skips every `tui_*` screen, runs each step `define_steps` left picked in order (`==> <label>` before each), stops at the first failure and exits 0 or 1. It never reboots; the caller does. `prompt_yna` answers yes, and `safe_copy` replaces an existing config without asking, after copying a file to `<name>.bak.<time>` (Oh My Zsh leaves a stock `~/.zshrc` that must give way to ours); `pause_and_continue` and `prompt_with_default` return at once; `paru` gets `--noconfirm`; `chsh` goes through `sudo`. `UMMITOS_DRY_RUN=1` still works in both modes. Test it with `check-installer.sh`, on stubs.

## Updates follow releases

The installer copies files, so moving the clone alone changes nothing a person sees. `script/misc/release.sh update <clone>` (the UmmItOS row of `update.sh`, and Update now in Settings → Update) does both halves, for a copied and a linked install alike:

1. **The clone.** It reads the newest stable `vX.Y.Z` tag of the project's GitHub repository, whatever the clone calls its remote (`-rc` and others are ignored; `UMMITOS_REPO` points a test elsewhere), and fetches only that tag (a first `--tags` on a one-commit clone is 280 MB of old wallpapers). A one-commit clone gets every commit but no old file contents (1.5 MB), since without them git cannot tell which version is newer. It waits while the screen is locked, then fast-forwards. A clone past the newest release stays where it is, and one with commits of its own is refused. Settings → Update, "Version to follow", changes this (see below). A deleted clone is downloaded again, and lock files a power cut left in it are cleared when no git runs there.
2. **The desktop.** `release.sh apply <clone>`, run from the new release so that a release can bring its own steps. It first downloads every old config version the clone lacks in one request, since reading them later would download each by itself, and stops before any config file changes if that fails. It then offers the packages the release added, swaps the shell folder in one move and restarts the shell (the old folder comes back if the new shell does not start, also when the run before was cut off), copies the scripts with `doctor.sh --fix scripts` (a script you edited is kept as `.bak`), then goes through the other rows of `iso/copy-list` file by file.

A config file that equals any version a release shipped is not yours, so it is replaced. One you edited is merged with `git merge-file` against the shipped version it is nearest to, after a backup; if both sides changed the same lines it stays as it is and is listed in `~/.local/state/ummitos/kept`. A file you deleted stays deleted, and a folder with nothing of ours in it (your own Neovim config) gets nothing; `~/.wallpaper` always gets the new pictures. A file that cannot be written fails the update, so the next one tries again. **Copy the shell with `cp -R`, never `-L`:** `sounds/` links to `/dev/null`, and following that link tries to make a device.

**Version to follow.** Settings → Update writes `channel=master` or `channel=release` to `~/.config/ummitos/desktop.conf`, and `release.sh` reads it, so the terminal updater follows it too. The installer, the package lists, the shell and the dotfiles are one clone, so one choice covers them all. `master` fast-forwards to the newest commit on `master`. `release`, once picked, also goes back: a clone past the newest release returns to its tag with `git reset --keep`, and is refused when it holds commits that are not on `master` or edits that do not fit. With no `channel=` line, nothing ever goes back. `master` is kept in the clone as `refs/remotes/ummitos/master`: under `refs/remotes`, so that `list_shipped` of an older release, which runs the way back, still counts the files from `master` as ours. The pick itself installs nothing; Update now does. On that page the UmmItOS card checks and updates UmmItOS alone (`release.sh update`); Check all and Update all cover every package too (`update.sh`). New installs always start on the newest release.

`refs/ummitos/applied` in the clone is the release that is live. It moves only at the end, so an update cut off anywhere is finished by the next one. The login screen in `/usr/share/ummitos/greeter` and the fcitx5 files are not updated: `install/setup-dm.sh` and `post-install.sh` own those. A first-boot test that sets `UMMITOS_REF` to a branch clones that branch as it is. `check-release.sh` tests all of this.

## Installing from the Arch ISO (archinstall)

`install/archinstall/install.sh` is the front door: "Standard" opens archinstall with `config.json`, and "Full encryption" wipes a disk the person names (they retype its name to confirm), builds the LUKS2 + LVM layout with `luks-disk.sh` (which first asks for cryptsetup's `--iter-time`; `UMMITOS_LUKS_ITER_TIME` presets it), and runs archinstall in pre-mounted mode with `config-luks.json`, so the person still fills in the user, passwords and time zone in archinstall's menu. `luks-grub.sh` then installs GRUB, which can open an encrypted `/boot` only with PBKDF2 (never argon2). `config-luks.json` must equal `config.json` except for the disk, the bootloader and its last command; `check-archinstall-config.mjs` fails when they drift. How it was proven, and what was not, is in `.claude/skills/verify-ummitos/features/install-e2e.md`. Test it with `vm.sh install luks`.
