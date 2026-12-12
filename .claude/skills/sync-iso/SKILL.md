---
name: sync-iso
description: Bring the live ISO in line with this checkout. Finds which ISO inputs changed, rebuilds the ISO with iso/build.sh in Docker, then checks the image against the repo with sync-check.sh. Use after a change to anything the ISO ships (copy-list sources, iso/, configs/, script/, the package lists), before an ISO is released, or when the user says sync the ISO or types /sync-iso.
---

# Sync the live ISO

The ISO is a built file. This skill rebuilds it from the current checkout and proves the image matches the repo. The input list and the reason are in [.claude/rules/iso.md](../../rules/iso.md).

## Steps

1. **Find what changed.** Compare the branch with master:
   ```sh
   git diff --name-only master...HEAD
   ```
   Keep only the paths that are ISO inputs (the rule file lists them). If none is, say so and stop: nothing to sync.

2. **Check Docker.** `docker info` must work. `iso/build.sh` runs `docker run --privileged`. If Docker is unavailable, say so and stop.

3. **Rebuild.** Run it in the background, because it takes a long time (AUR builds and a full package install) and needs network:
   ```sh
   iso/build.sh > "$scratch/iso-build.log" 2>&1; echo "build exit=$?" >> "$scratch/iso-build.log"
   ```
   `$scratch` is the scratchpad folder. Read the log when the build finishes. A failed AUR build leaves its log in `iso/work/aur/`. The build needs `configs/quickshell/resources`; if it is empty, run `git submodule update --init` first.

4. **Check the image.** Name the new ISO in `iso/out` (`find iso/out -name '*.iso' -newer <start time>`), then:
   ```sh
   .claude/skills/sync-iso/scripts/sync-check.sh iso/out/<name>.iso
   ```
   It prints each problem as `<file>: <what>` and ends with `N matched, M problem(s)`. Exit 0 means every copy-list file, every overlay file, the wallpaper and every listed package match.

5. **Report.** Give the inputs that changed, the ISO path and size, the build exit code and the check result. Name the boot files (grub, syslinux, efiboot) as not checked by the script, because only the build itself puts them in place.

6. **Test it.** The boot files and the live session are not covered here. Run `/iso-test` (`.claude/skills/iso-test/`) on the ISO before it is published.

## Limits

- `sync-check.sh` does not see boot files or a package removed from the list. Those show only after a rebuild.
- It checks the ISO against the checkout it runs in. To test an open branch against an ISO built from another branch, run the script from that branch's worktree; a differing file shows as a problem. That is the drift to fix by rebuilding.
- Do not upload, publish or commit the ISO. `iso/out` and `iso/work` are git-ignored. Upload only when the user asks and names where.
