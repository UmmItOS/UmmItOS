# UmmItOS

<a href="https://archlinux.org"><img height="64" src="https://img.shields.io/badge/Arch-1793D1?logo=arch-linux&logoColor=fff" alt="Arch Linux"></a>
<a href="https://hyprland.org"><img height="64" src="https://img.shields.io/badge/Hypr-1A1B26?logo=hyprland&logoColor=fff" alt="Hyprland"></a>

UmmItOS is an Arch Linux + Hyprland desktop, packaged as a terminal installer and a dotfiles bundle. Its desktop shell is written in QML on Quickshell: the bar, notifications, launcher, lock screen, settings and more, in English, written Cantonese and Taiwanese Mandarin.

**Latest release:** [v1.14.0](https://github.com/UmmItOS/UmmItOS/releases/tag/v1.14.0). Every version is on the [releases page](https://github.com/UmmItOS/UmmItOS/releases).

## What you need

- Arch Linux. The installer refuses anything else, and refuses to run as root.
- An AMD or Intel GPU. NVIDIA is not supported: the installer warns and goes on.
- `git` and `paru`. `setup.sh` offers to install both.

## Install

### On an Arch system you already have

```sh
curl -fsSLO https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/setup.sh
bash setup.sh
```

It asks before each step: install `git` and `paru` if missing, clone the repo, then open the installer menu. The menu is a checklist of packages, GPU drivers, Oh My Zsh, the dotfiles and the login screen. It asks before it overwrites a config you already have. Reboot when it finishes, log in, then tune the rest inside the Hyprland session:

```sh
cd UmmItOS && ./post-install.sh --start-config
```

### From the Arch ISO

Boot the official Arch ISO, connect to the network, then run:

```sh
curl -fsSLO https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/install/archinstall/install.sh
bash install.sh
```

It asks for a standard install or full disk encryption (LUKS2, UEFI only, it wipes the disk you name after you type its name again). The first boot then finishes the desktop setup by itself and reboots.

## Try it first

The live ISO starts straight into the desktop and installs nothing. There is no download yet, so build it (Docker, the submodules and about 15 GB of disk; see [iso/README.md](./iso/README.md)):

```sh
git clone --recursive https://github.com/UmmItOS/UmmItOS.git
cd UmmItOS && iso/build.sh
```

## Use

| Keys | Opens |
|---|---|
| Super + Return | Application launcher |
| Super + / | Cheat sheet of every shortcut |
| Super + T | Terminal (kitty) |
| Super + M | SAO menu |
| Super + X | Session menu |
| Super + L | Lock screen |
| Super + H | Health check |

The gear beside the power button opens Settings: recording, packages, updates, the Claude Code agent, Cache, language and more. Cache finds the pacman, paru, docker, npm and other caches and empties the ones you tick in a terminal that asks for your password. The language is English, written Cantonese or Taiwanese Mandarin.

## Update

- **The system:** Super + Shift + Return, or the update button in the bar, opens a menu to tick pacman, AUR, Oh My Zsh and flatpak.
- **UmmItOS itself:** Settings → Update shows whether the shell is linked to your UmmItOS folder. When it is, it shows the release you run and the newest one, and its button moves that folder to the newest release tag, never to `master`. When it is not linked, it says so and does nothing.

## More

The design and the rules the code follows are in [CLAUDE.md](./CLAUDE.md).

## Contributing

See the [contributing guidelines](./DOCS/CONTRIBUTING.md).

## Star me!

If you like these dotfiles, please leave a star — it keeps me motivated to maintain the repo I use every day. Thank you!

[![Star History Chart](https://app.repohistory.com/api/svg?repo=UmmItOS/UmmItOS&type=Date&background=0D1117&color=b562f8)](https://app.repohistory.com/star-history)

## License

AGPLv3. See [LICENSE](./LICENSE).
