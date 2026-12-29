---
name: iso-test
description: Test the whole live ISO built from the current HEAD. Builds it with iso/build.sh, then checks the image against HEAD, what iso/README.md promises, the BIOS and UEFI boot, and a live session logged in over serial as ummitos. Use when the user types /iso-test, asks to test the ISO, or before an ISO is published or a release is cut.
---

# Test the live ISO

This tests one ISO, built from the current HEAD, against every expectation the project has written down. It is the whole test, not a spot check: a failed expectation is a FAIL line in the report, and the run exits non-zero.

Run it with:

```sh
.claude/skills/iso-test/scripts/iso-test.sh            # build from HEAD, then test everything (about 45 min)
.claude/skills/iso-test/scripts/iso-test.sh --reuse    # reuse the newest ISO if it was built from this HEAD
.claude/skills/iso-test/scripts/iso-test.sh --iso PATH # test an ISO you name; the report says HEAD was not checked
.claude/skills/iso-test/scripts/iso-test.sh --skip-boot  # build and image checks only (a few minutes after the build)
```

Start it in the background (`run_in_background`). The build takes a long time. Read the report when it finishes. Everything the run writes goes to `iso/out/iso-test-<time>/` (git-ignored): `report.txt`, `result.json` (written only by a full run from HEAD: the release commit is refused without a passing one on the current ISO inputs), `build.log`, the boot and desktop screenshots (`boot-bios.png`, `boot-uefi.png`, `live-desktop.png`), and `live.txt`.

## What is tested

The run stops before the build if an ISO input has uncommitted changes: the build reads the working tree, so the result would not be HEAD's.

| Area | Expectation | Checked by |
|---|---|---|
| Build | `iso/build.sh` exits 0 from HEAD | `iso-test.sh` |
| Content | every copy-list file, overlay file, the wallpaper and the `.zshrc` edit match HEAD | `sync-iso/scripts/sync-check.sh` |
| Packages | every package in the generated list is installed in the image | `sync-check.sh`, and `live-checks.py` in the live session |
| Packages | the generated list is not empty, and the image's pacman database holds more than 100 packages (so an empty list cannot pass every check) | `image-checks.sh` |
| Left out | no `archinstall`, `arch-install-scripts`, `greetd`, `cage`, `base-devel`, `sudo`, `openssh`, `speech-dispatcher`, `espeak-ng`, `grub`, `efibootmgr`, `refind`, `clonezilla`, `fsarchiver`, `partclone`, `partimage`; no NVIDIA | `image-checks.sh`, then `live-checks.py` |
| Left out | no `install-menu.sh`, `setup.sh`, `post-install.sh`, `install/`, `lib/` in the image root or the live home | `image-checks.sh`, `live-checks.py` |
| Left out | no Apple SF font files (SF Pro, Mono, Compact): the installer downloads them, the image must not carry them | `image-checks.sh` |
| In | `mesa`, `vulkan-radeon`, `vulkan-intel` | `image-checks.sh` |
| Users | `ummitos` is uid 1000; `root` is locked, and a `root` login is refused on the serial console | `image-checks.sh`, `live-checks.py` |
| Login | `ummitos` logs in with password `ummitos`; tty1 logs it in with no prompt | `image-checks.sh`, `live-checks.py` |
| First run | the first-run marker is set, so `post-install.sh` does not start | `image-checks.sh` |
| Wallpaper | `~/.wallpaper` holds only the shipped pictures, under 20 MB | `image-checks.sh`, `live-checks.py` |
| Personal data | no other user's home path in the live home; the git author address is not in the image | `image-checks.sh` |
| Leftovers | no `.git` folders, `*.orig`, `*.rej`, `*.log`, `__pycache__`, key or `.env` files, private key text | `image-checks.sh` |
| Boot media | BIOS and UEFI El Torito entries; volume label `UMMITOS_LIVE` | `image-checks.sh` |
| Journal | the journal is volatile (in RAM), so changes are lost at shutdown | `image-checks.sh` |
| Modes | `/etc/shadow` is `-r--------` (root only); `/root` is `drwxr-x---`; the live home belongs to uid 1000 | `image-checks.sh` |
| Resources | the quickshell brand images are in the live home and none is empty | `image-checks.sh` |
| Repo | `iso/work` and `iso/out` are git-ignored | `iso-test.sh` |
| Static profile | the copy list equals `copy-config.sh`; the profile checks pass | `verify-ummitos/scripts/check-iso.sh` |
| Boot, BIOS | the machine boots and the screen is not blank after 150 s | `iso-test.sh` (QEMU screendump) |
| Boot, UEFI | the same under OVMF | `iso-test.sh` |
| Live | `sudo`, `archinstall` and `greetd` are not on the PATH; the installer scripts are not in the home | `live-checks.py` |
| Live | every listed package is installed (`pacman -Q`) | `live-checks.py` |
| Live | the desktop programs are on the PATH (Hyprland, hyprctl, qs, kitty, zsh, starship, fastfetch, mpv, yazi, grim, zbarimg, nmcli, bluetoothctl, wpctl, fcitx5, wl-copy, cliphist, hypridle, hyprpicker, playerctl, gpu-screen-recorder, tesseract, upower, notify-send, magick, wlrctl) | `live-checks.py` |
| Live | the shell's entry file is in place; `~/.zshrc` parses; every shipped `script/**/*.sh` parses | `live-checks.py` |
| Live | fontconfig finds the shell's icon font, so the bar draws icons and not their names | `live-checks.py` |
| Live | a default route exists (the VM's user network) | `live-checks.py` |
| Live | the live user is in audio, video, input and render; oh-my-zsh is not in the image; bluetooth.service is enabled | `live-checks.py` |
| Live | Hyprland and the shell (`qs`) are running on tty1 after the autologin, and exactly one Hyprland runs | `live-checks.py` |
| Live | the desktop screen is not blank | `iso-test.sh` (QEMU screendump) |

## How the live session is reached

The ISO's kernel and initramfs boot directly, with `console=ttyS0` added to the boot options from the ISO's own loader entry. That puts a serial console on the QEMU socket, which `live-checks.py` drives: it logs in as `ummitos` and runs each check. The bootloader itself is tested separately by the two screendumps. The ISO's shipped boot options have no serial console, so the serial session needs this direct boot.

## Reading the result

1. Read `report.txt`. Result lines start with PASS, FAIL or NOTE; the `ISO:` line, the `image:` summary and the indented detail under a FAIL are context. The last line is the count.
2. For a FAIL in the live session, read `live.txt`; each failed check shows its exit status and the first lines it printed.
3. Look at the screenshots with the Read tool. A non-blank screen passes the check, but it does not prove the desktop is right: judge `live-desktop.png` yourself (the wallpaper, the bar, no error dialog).
4. Report the counts and each FAIL with its detail. Do not say the ISO is good while any line is FAIL.

## Limits

- A check that needs the keyboard or a real GPU is judged from the screenshot, not from the script. The VM uses a virtual GPU; if Hyprland does not start there, the FAIL is real for the VM and the report says so. It does not prove the desktop fails on real hardware.
- The live checks run as `ummitos` only. They do not test a login through the graphical greeter, because the live image has none (greetd is left out on purpose).
- Installing from the ISO is not tested here. Install testing is `verify-ummitos`'s `vm.sh install`, which uses the official Arch ISO and the installer.
- The run does not upload or publish the ISO. The ISO is in `iso/out` and is git-ignored.
- Each boot takes minutes. Running the full set is slow; the image checks alone are quick (`--skip-boot`).
- One VM runs at a time with 2048 MiB and 2 cores (peak resident 2.2 GiB). `VM_MEM=<MiB>` changes it; 1536 also passed once (peak 1.7 GiB).
