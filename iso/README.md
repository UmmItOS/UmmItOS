# UmmItOS live ISO

A bootable Arch ISO that starts straight into the UmmItOS desktop (Hyprland and the Quickshell shell) so you can try it. Nothing is installed and changes are lost at shutdown.

## Build

```sh
iso/build.sh
```

Needs Docker, the submodules (`git submodule update --init`) and about 15 GB of free disk. It runs `mkarchiso` in a privileged `archlinux` container, builds the `aur/` packages of `install/packages_main` into a local repo, and takes 20 to 40 minutes. Work files go to `iso/work/` (log in `iso/work/build.log`), the result to `iso/out/ummitos-live-<date>-x86_64.iso`. Both folders are gitignored.

The package list is generated: `iso/packages.base` (releng without its installers) plus the official packages of `install/packages_main`. The files copied into the live home are `iso/copy-list`, kept equal to `install/copy-config.sh` by `.claude/skills/verify-ummitos/scripts/check-iso.sh` (static, no Docker).

## Left out on purpose

- Every way to install: `archinstall`, `arch-install-scripts`, the cloning and bootloader tools, `install-menu.sh`, `setup.sh`, `install/`. To install, boot the official Arch ISO and run `archinstall --config-url https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/install/archinstall/config.json`.
- The login screen (`greetd`, `cage`), `base-devel`, `sudo`, `openssh`, speech support, and the first-run and `post-install.sh` flow (its marker is pre-set).
- NVIDIA drivers. GPU support is `mesa`, `vulkan-radeon` and `vulkan-intel`.
- The owner's wallpapers (`.wallpaper`, about 258 MB). The image carries one picture drawn for it, `iso/wallpaper/UmmItOS.jpg`, which `build.sh` puts in `~/.wallpaper`.

The user is `ummitos`, logged in on tty1 without a password prompt, which starts Hyprland once. Its password is also `ummitos`, which the lock screen asks for. root cannot log in.

## Try it in QEMU

```sh
qemu-system-x86_64 -enable-kvm -m 4G -smp 4 -cpu host -device virtio-vga-gl -display gtk,gl=on \
    -bios /usr/share/edk2/x64/OVMF.4m.fd -cdrom iso/out/ummitos-live-*-x86_64.iso -boot d
```
