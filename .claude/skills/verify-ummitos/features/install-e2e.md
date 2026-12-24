# Install end to end (VM)

Boots the official Arch ISO in QEMU/KVM with UEFI, so an install can be tested the way a user does it. `scripts/install-vm.sh` is the driver; state (ISO, disk, firmware variables) lives in `~/.local/state/verify-ummitos/vm`, never in `/tmp`.

```sh
V=.claude/skills/verify-ummitos/scripts
$V/install-vm.sh fetch            # ISO download, pinned sha256 and PGP signature check; unpacks the kernel
$V/install-vm.sh up iso           # boot the live ISO (about 55 s to the login prompt)
$V/install-vm.sh login            # sign in as root on the serial console
$V/install-vm.sh mirrors          # point the live ISO at Taiwan mirrors (the random default once stalled a run)
$V/install-vm.sh exec '<cmd>' 60  # run one command; prints its output, returns its exit code (124 on timeout)
$V/install-vm.sh down             # stop the VM (reset also erases the disk)
$V/install-vm.sh up disk          # boot what was installed; VM_DISPLAY=gtk shows a window
```

## Facts measured on the 2026.12.01 ISO (archinstall 4.5)

- The ISO's kernel is booted directly with `console=ttyS0`; the ISO is a virtio disk (a `media=cdrom` drive never showed up). The serial login is `root`, no password.
- The guest sees the host at `10.0.2.2` (user-mode networking), so a config can be served from `python3 -m http.server --bind 127.0.0.1`.
- `archinstall --config-url URL --creds-url URL --silent` installs without a question, but only in the **foreground**: started with `&`, its `useradd` failed every time. `exec` runs in the foreground; give it a long timeout.
- The ESP partition needs flags `["boot","esp"]`. The sample config in the archinstall repo still says version 2.8.6; check a config against the pinned ISO, not the samples.
- `custom_commands` run as root in the chroot. A systemd unit has no tty, so an interactive installer cannot run from one.
- `exec` keeps one shell: a command that calls `exit` ends it, and `login` must be run again.

## The shipped config

`install/archinstall/config.json` holds what is the same for everyone: hostname `arch`, GRUB, pipewire, NetworkManager, `git`, `base-devel`, `curl`. It has no disk, user or password, so a person fills those in the archinstall menu; `check-archinstall-config.mjs` refuses a key archinstall 4.5 does not read and any of those private ones. `custom_commands` verify the sha256 embedded in the command before chmod, enable or execute; refresh those hashes in the same commit as any change to `first-boot.sh`, the unit, `luks-grub.sh` or `luks-disk.sh` (the static check enforces it). The official packages are not listed in the templates either: the generator merges the non-AUR entries of `packages_main` (and `packages_gpu` on an AMD machine, `packages_laptop` on a laptop) into `packages` at install time, enables multilib via `additional-repositories` when a merged entry needs it, and inserts a command before the unit is enabled that writes `/etc/ummitos-first-boot.conf` pinning the first-boot clone to the repository HEAD resolved at generation time.

Through `install.sh` both choices ask once, then install without a question. The standard choice prompts in the generator for the disk (listed with `lsblk`, then typed again to confirm), a username (default `ummitos`) and a password typed twice. The full-encryption choice prompts for the disk in `install.sh` itself (typed again to confirm), runs `luks-disk.sh` where cryptsetup still asks the LUKS passphrase, and then prompts only for the username and password in the generator. Both download `gen-standard-config.py` and verify its embedded sha256, download the three package lists, and run the generator locally: the generated config and `creds.json` (mode `0600`, root password equal to the user's) stay in a `mktemp` directory on the live ISO, so no password or hash is ever in the repo, and archinstall runs from them with `--silent` (the LUKS path adds `--skip-boot` and keeps its pre-mounted template disk config untouched). `UMMITOS_DISK`, `UMMITOS_USER` and `UMMITOS_PASS` override the prompts, for tests only. A failed archinstall run prompts on `/dev/tty` to refresh mirrors with reflector and retry; any other answer exits 1.

To install it in the VM: `python3 -I $V/install-e2e-config.py <dir>` adds a disk, the user `ummitos` (prompt `ummitos@arch`) and a throwaway password, serve `<dir>` with `python3 -m http.server --bind 127.0.0.1` and the bare clone over the git daemon on 9418 (`install-e2e-config.py` writes `UMMITOS_REPO`/`UMMITOS_REF` into the first-boot conf, so without the daemon the first-boot clone fails), then in the guest `$V/install-vm.sh mirrors` and `archinstall --config-url http://10.0.2.2:8000/config.json --creds-url http://10.0.2.2:8000/creds.json --silent </dev/null` through `exec` with a long timeout. Measured 2026-12-15 (HEAD `9d067e8`, two full `archinstall-test --all` runs): rc 0, `/dev/vda2` at `/` and `/dev/vda1` at `/boot`, hostname `arch`, user `ummitos` uid 1000 in `wheel`, `git`/`base-devel`/`curl` present, GRUB with `/boot/grub/grub.cfg`, `fstab` listing `/` and `/boot`, and boots cleanly to the login prompt after the first-boot reboot.

## First boot (the UmmItOS install itself)

`config.json` downloads `first-boot.sh` and `ummitos-first-boot.service` and enables the unit. At the first boot it runs as root, waits for the network, and clones this repo into that user's home at the commit pinned in `/etc/ummitos-first-boot.conf` by the generator (a 40-hex `UMMITOS_REF` clones without `--branch` and checks the sha out; without a pin it resolves the latest release tag as before; shallow either way, with only the resources submodule inited; the wallpaper comes from the shipped default pictures via copy-config). It then writes a passwordless sudo rule for the user with uid 1000 and runs `UMMITOS_UNATTENDED=1 ./install-menu.sh` as that user, which copies the configs, builds the AUR packages archinstall did not install (the official ones already came in during the archinstall phase), and sets up the login screen, before writing `/var/lib/ummitos/first-boot.done`, disabling itself and rebooting. The rule is removed when it ends, by the script and again by the unit's `ExecStopPost`, and a stale rule from a power cut is removed by the unit's `ExecStartPre` at the next start. The greetd and getty@tty1 units carry a drop-in condition on the done mark, so no login prompt appears until first boot completes; the other ttys stay available for rescue. If it fails, `/etc/issue.d/ummitos-first-boot.issue` tells you above the login prompt, the unit stays enabled and retries at the next boot, and the log is `/var/log/ummitos-first-boot.log`.

`vm.sh install` runs the install with the test overlay: it points the first-boot files and the clone at the host (`git daemon` on 9418, the files on 8000), so the clone is forced to the committed `HEAD`, not `master` — but the first-boot/install/luks scripts themselves are copied from the working tree, so a dirty tree tests dirty scripts against a HEAD clone. The first boot is a dry run (`UMMITOS_DRY_RUN=1`) unless `E2E_REAL=1`. Measured 2026-12-15 (HEAD `9d067e8`, dry run on both standard and luks): the unit cloned the pinned commit with `configs/quickshell/resources`, ran the picked steps in order with no terminal, printed `== done; rebooting`, wrote the done mark, removed the rule, disabled itself, rebooted, and reached the `login:` prompt on the next boot. Measured 2026-12-24 to 25 (HEAD `79d07b8`, standard and luks): both drop-ins hold greetd and the tty1 login back until the done mark exists, and after the first boot the mark is there, the sudo rule is gone and the unit is disabled. Earlier (2026-12-10), a forced failure left the notice, no done mark and no rule. Read the result by booting the ISO again, `mount /dev/vda2 /mnt` (standard layout only; on the LUKS variant `/dev/vda2` is the LUKS2 container and cannot be mounted directly — unlock it first), and reading `/mnt/var/log/ummitos-first-boot.log`.

## Full encryption (`vm.sh install luks`)

`install/archinstall/install.sh` asks "Standard" or "Full encryption". Full runs `luks-disk.sh` (EFI partition, LUKS2 with PBKDF2, LVM with swap, root and home on btrfs, mounted at `/mnt`), then the generator asks the username and password once and archinstall runs unattended in pre-mounted mode with the generated config and creds and `--skip-boot`, then `luks-grub.sh` in the new system (initramfs hooks `sd-encrypt` and `lvm2`, `rd.luks.name`, `GRUB_ENABLE_CRYPTODISK=y`, `grub-install`). `vm.sh install luks` runs that with the passphrase `ummitos`; after `vm.sh boot`, type it at the GRUB prompt and again at the initramfs prompt (a keyfile would remove the second one; not done).

Proven in the VM (UEFI, 2026.12.01 ISO; re-measured 2026-12-15 on HEAD `9d067e8`): `cryptsetup open` on `/dev/vda2` + `vgchange -ay vol` mounts `vol/root` at `/`, `vol/home` at `/home`, and ESP at `/boot/efi`; `GRUB_ENABLE_CRYPTODISK=y`, `/boot/grub/grub.cfg`, `lsinitcpio` `cryptsetup`, `fstab` `/` and `/home`, and `git`/`base-devel`/`curl` all pass; typing the passphrase 60 s apart at GRUB and initramfs completes the first boot and reaches the `login:` prompt on the following boot. Facts behind the design:

- archinstall 4.5 cannot do this itself: it encrypts with argon2 (GRUB reads only PBKDF2), refuses to encrypt `/boot`, and cannot find the root of an LVM-on-LUKS layout, so its own bootloader step dies with "Could not detect root". Hence `--skip-boot` and `luks-grub.sh`.
- archinstall writes `fstab` only when it finishes. A run that dies early leaves an empty `fstab`, and `/home` is then not mounted at the next boot.
- `mkinitcpio -P` exits 1 inside the install chroot even when the image is good; `luks-grub.sh` checks the image for `cryptsetup` instead.
- Do not use the `keymap` hook with `systemd`: it is the busybox hook and warns that `/usr/bin/ash` is missing. `sd-vconsole` does that job.
- A rerun on the same disk first needs the old `crypt` and `vol` volumes closed; `luks-disk.sh` does that.

Not proven: BIOS boot, a wrong passphrase, archinstall's own menu (only `--silent` ran), real hardware, Secure Boot.

## Not proven here

A real (not dry) first-boot install: paru, the AUR builds and the greetd login screen after the reboot. That is the next phase.

Real hardware (AMD GPU, battery, Bluetooth), Secure Boot, and the ISO's own boot menu (the kernel is started directly).

## Bumping the ISO

Change `ISO`, `ISO_SHA256` and `MIRROR` in `install-vm.sh` together, then rerun the install and fix the config for any schema change.
