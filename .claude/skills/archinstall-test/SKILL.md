---
name: archinstall-test
description: "Test the archinstall install path of UmmItOS end to end: the static checks, the shipped config (standard) and full encryption (luks) in the VM, each installed disk booted to a login prompt. Use when the user types /archinstall-test, asks to test the install, or before a release."
---

# Test the archinstall install

One run checks the install path against every expectation in the table below. Each expectation is one PASS or FAIL line in the report, and the run exits non-zero on any FAIL.

## Run it

```sh
.claude/skills/archinstall-test/scripts/archinstall-test.sh --static    # seconds: configs, shellcheck, installer checks, no VM
.claude/skills/archinstall-test/scripts/archinstall-test.sh --standard  # VM: the shipped config, then the installed disk
.claude/skills/archinstall-test/scripts/archinstall-test.sh --luks      # VM: full encryption, then the installed disk
.claude/skills/archinstall-test/scripts/archinstall-test.sh --all       # --static, then --standard, then --luks
```

A VM mode takes a long time: the install and the first boot each allow 30 minutes. Start it with `run_in_background` and read the report when it finishes.

Before a VM mode:

- Commit the install path (`install/archinstall`, `install/packages_main`, `.claude/skills/verify-ummitos/scripts`). The first boot clones the committed HEAD, while the configs come from the working tree. The run refuses to start with uncommitted changes there.
- Stop any `verify-ummitos` VM with `vm.sh down`. Each VM mode runs `vm.sh reset`, which erases the disk in `~/.local/state/verify-ummitos/vm`, and it refuses to start while a VM runs there.
- Needs KVM, QEMU with OVMF, `ss`, shellcheck, node, python3, and network for the first `fetch` (the pinned ISO).

Everything goes to `iso/out/archinstall-test-<time>/` (git-ignored): `report.txt`, `result.json` (the modes run and their counts; the release commit is refused unless static, standard and luks each passed on the current install files, in one run or several), `checks.txt` (each check's exit status and output), `<mode>-install.txt`, `<mode>-iso.txt`, and the serial logs `<mode>-boot1.log` and `<mode>-boot2.log`.

## What is tested

In the status column, **measured** gives the date of a full passing run. The latest is 2026-12-31 on `166a93f` with the 2026.12.01 ISO: static, standard and luks, 40 passed, 0 failed.

| Mode | Expectation | Checked by | Status |
|---|---|---|---|
| static | `install/archinstall/config.json` and `config-luks.json` are valid for archinstall 4.5: keys it reads, no private keys, first-boot unit enabled, runs unattended, the first boot clones the newest release with nothing overriding it, and full encryption asks for the LUKS `--iter-time` before it touches the disk | `check-archinstall-config.mjs` | static |
| static | The installer helpers pass (prompts, `setup.sh` cloning the newest release and never `master`, Oh My Zsh, greetd switch, unattended mode, the font, GPU drivers). Not archinstall itself | `check-installer.sh` | static |
| static | NvChad is wired in (config files, copy step, ISO copy list, `neovim` and `ripgrep`, `EDITOR` and `VISUAL`), and `prefetch_nvim_plugins` does nothing without our config, fails softly offline and installs the plugins online (needs the network, about 30 s) | `check-nvim.sh` | static |
| static | shellcheck passes on `install/archinstall/*.sh` | shellcheck | static |
| static | `bash -n` passes on `install/archinstall/*.sh` | `bash -n` | static |
| static | `install-e2e-config.py` compiles | `compile()` | static |
| static | `gen-standard-config.py` compiles | `compile()` | static |
| standard | The install exits 0 (`archinstall --silent </dev/null`) | `vm.sh install` | measured (2026-12-15, rc 0) |
| standard | The disk mounts from a second ISO boot: `/dev/vda2` at `/`, `/dev/vda1` at `/boot` | `install-vm.sh exec` | measured (2026-12-15) |
| standard | Hostname is `arch` | `/etc/hostname` | measured (2026-12-15) |
| standard | User `ummitos` is uid 1000 and in `wheel` | `arch-chroot id` | measured (2026-12-15) |
| standard | `git`, `base-devel` and `curl` are installed. `base-devel` and `curl` are also in `packages_main` | `pacman -Q` | measured (2026-12-15) |
| standard | After the first boot (a third ISO boot reads the disk again): the cloned repo has `configs/nvim`, and, after the test installs `neovim` and `ripgrep` (the dry-run first boot skips `packages_main`), as user `ummitos` `Lazy! sync` downloads NvChad and builds its theme cache on the installed system | `test -f`, `runuser`, `nvim --headless` | measured (2026-12-17, 14 passed) |
| standard | GRUB is installed and its config is on `/boot` | `pacman -Q grub`, `grub.cfg` | measured (2026-12-15) |
| standard | `fstab` lists `/` and `/boot`. There is no separate `/home` in this layout | `grep /etc/fstab` | measured (2026-12-15) |
| standard | First-boot script installed, unit enabled | `test -L` in `multi-user.target.wants` | measured (2026-12-15) |
| standard | First boot finishes: its done line is on the serial console, then it reboots | `serial.log` | measured (2026-12-15) |
| standard | The installed disk boots to a login prompt after that reboot | `serial.log` | measured (2026-12-15) |
| luks | `install.sh` (`luks-disk.sh`, `archinstall --skip-boot`, `luks-grub.sh`) exits 0 | `vm.sh install luks` | measured (2026-12-15) |
| luks | The disk mounts from a second ISO boot: LUKS on `/dev/vda2` opens with the passphrase, `vol/root` at `/`, `vol/home` at `/home`, the ESP at `/boot/efi` | `cryptsetup`, `vgchange`, `mount` | measured (2026-12-15) |
| luks | Hostname is `arch`; user `ummitos` is uid 1000 and in `wheel` | as standard | measured (2026-12-15) |
| luks | `git`, `base-devel` and `curl` are installed | `pacman -Q` | measured (2026-12-15) |
| luks | the same NvChad checks after the first boot as standard | as standard | measured (2026-12-20, `--all` on `63ea734`, 36 passed) |
| luks | GRUB is installed, `GRUB_ENABLE_CRYPTODISK=y`, `grub.cfg` exists | `pacman -Q grub`, `grep`, `test` | measured (2026-12-15) |
| luks | The initramfs has `cryptsetup` | `lsinitcpio` | measured (2026-12-15) |
| luks | `fstab` lists `/` and `/home` | `grep /etc/fstab` | measured (2026-12-15) |
| luks | First-boot script installed, unit enabled | as standard | measured (2026-12-15) |
| luks | First boot finishes: done line, then a reboot | `serial.log` | measured (2026-12-15) |
| luks | Typing the passphrase at GRUB and at the initramfs, after each start, reaches the login prompt | `install-vm.sh key`, `serial.log` | measured (2026-12-15) |
| standard, luks | greetd and the tty1 login wait for the first boot's done mark | `grep` in both drop-ins | measured (2026-12-24 standard, 2026-12-25 luks) |
| standard, luks | After the first boot the done mark exists, the passwordless sudo rule is gone and the unit is disabled | `test` | measured (2026-12-24 standard, 2026-12-25 luks) |

## How the VM is driven

- `vm.sh install` (or `install luks`) fetches and boots the live ISO, points it at the Taiwan mirrors, serves the configs from the working tree and runs `archinstall` (or `install.sh`) over `exec`. It leaves the live ISO running.
- The run then boots the live ISO again with `install-vm.sh up iso` and reads the installed disk: `mount /dev/vda2` (standard) or `cryptsetup open` plus LVM (luks), then `arch-chroot`. The installed root has a password, so the serial login cannot reach it.
- `vm.sh boot` starts the installed disk. The first boot is a dry run and reboots. QEMU runs with `-no-reboot`, so the reboot ends QEMU, and the run starts the disk a second time for the login check.
- For luks, `unlock` types the passphrase `ummitos` at GRUB and again at the initramfs, 60 s apart. Those waits are fixed, not measured.
- Every VM and server the run starts is killed by the pid it recorded. The servers are the ones `vm.sh` starts on ports 8000 and 9418, found by the listener's pid. `vm.sh install` stops its own servers the same way, after checking their command line.

## Reading the result

1. Read `report.txt`. Each line starts with PASS, FAIL or NOTE. The last line counts them.
2. For a FAIL, read `checks.txt` (each check's exit status and output) or the serial logs for a boot FAIL.
3. A FAIL on a **measured** row means `install-e2e.md` is wrong or something regressed. A PASS on a **not yet checked** row is the first measurement: record it in `install-e2e.md`.
4. Do not say the install path is good while any line is FAIL.

## Limits

- Not proven here: real hardware, Secure Boot, BIOS boot (the VM is UEFI only), archinstall's own menu (only `--silent` runs), a wrong passphrase, and the graphical greeter.
- The standard choice of `install.sh` does not run in a VM: the standard mode gives `archinstall` a config from `install-e2e-config.py`. So the generator's disk layout, the prompts, the mirror retry and the Wi-Fi copy are covered by `check-archinstall-config.mjs` at most. For luks, swap and the `/boot/efi` line in `fstab` are not checked.
- The first boot is the dry run (`UMMITOS_DRY_RUN=1`). The real first boot (paru, AUR builds, the greetd login screen) is not tested. Nor is its failure path (the notice above the login prompt, the retry at the next boot).
- The standard layout has no separate `/home` (`install-e2e-config.py` makes `/` and `/boot` only), so no home line is checked for it.
- The NvChad stage runs `Lazy! sync` by hand as the user, not `copy-config.sh`: the first boot is a dry run, so the installer's own copy step and prefetch are covered by `check-nvim.sh` only. It needs the network and reads the unpinned NvChad `v2.5` branch, so a failure can be GitHub's. It does not open the editor on a screen.
- Only `git`, `base-devel` and `curl` are checked for packages. The packages archinstall adds for pipewire and NetworkManager are not in this repo, so they are not checked.
- A mirror that stalls fails the luks install slowly: `install.sh` asks on `/dev/tty` whether to retry, nobody answers, and the run FAILs with exit 124 after 30 minutes (2026-12-24). Look for `failed retrieving file` in `luks-install.txt`, then run `--luks` again.
- Serial console only: no screenshots. The keystroke waits for luks are fixed, so a slow GRUB loses the keys and the run FAILs.
- The VM gets 2 cores and 2048 MiB (`VM_CPUS` and `VM_MEM` change it). `--all` passed 36 of 36 that way, peak resident 2.2 GiB.
