---
paths:
  - "iso/**"
  - "configs/**"
  - "script/**"
  - "iso/wallpaper/**"
  - "install/packages_main"
  - "install/copy-config.sh"
---

# Live ISO

The live ISO (`iso/`, built by `iso/build.sh` in Docker) carries copies of parts of this repo. A change to one of those inputs leaves the ISO stale, so it is synced into the ISO too. Nothing is synced by itself: the ISO is a built file.

The inputs are the ones `iso/build.sh` reads:

- every source in `iso/copy-list` (`configs/`, `script/`, `iso/wallpaper`, `configs/.zshrc`, ...), copied into the live home
- `iso/airootfs/`, copied into the image root (`/etc`, the live user's state)
- the package lists: `iso/packages.base` and `install/packages_main` (its `aur/` lines too)
- the profile and boot files: `iso/profiledef.sh`, `iso/pacman.conf`, `iso/efiboot/`, `iso/grub/`, `iso/syslinux/`
- `iso/wallpaper/`

**Why:** a fix merged to master reaches people who download the ISO only after the ISO is rebuilt and published. Until then the ISO keeps the old script or config.

**How to apply:**

- When a change touches one of those inputs, run the `sync-iso` skill before the change is released. It rebuilds the ISO and checks the image against the repo with `sync-check.sh`.
- Before an ISO is published or a release is cut, run `/iso-test` (`.claude/skills/iso-test/`). It builds the ISO from HEAD and tests the whole thing: the image against HEAD, what `iso/README.md` promises, BIOS and UEFI boot, and a live session. A FAIL line blocks the release.
- If the ISO is not rebuilt yet, the pull request body says so and names the inputs that changed.
- Change the input and rebuild. Never edit a file inside `iso/out` or `iso/work`, and never put a file into the image by hand.
- The skill builds and checks. Uploading or publishing an ISO is outward-facing: do it only when the user asks, and to the place they name.
- `.claude/skills/verify-ummitos/scripts/check-iso.sh` still checks statically that `copy-list` matches `copy-config.sh`; it does not need Docker.
