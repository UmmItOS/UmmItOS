---
name: release
description: Cut an UmmItOS version (patch, minor or rc) - bump VERSION on a release branch, open its pull request, then after the owner merges it tag the merged commit, push the tag and publish the GitHub release with notes. Use when asked to release or "出 X.Y.Z", or when versions.md says a version is due.
---

# How to release

Nothing is committed to or pushed to `master`; the version lands through a pull request like every other change.

## 1. Start from the current trunk

`git fetch origin`, then `git switch -c release/vX.Y.Z origin/master`. The worktree must be clean, and every change meant for the version must already be merged into `origin/master`.

## 2. Bump `VERSION`

- A release candidate sets `RC = -rcN` and `NAME = UmmItOS vX.Y.Z-rcN`.
- A final release leaves `RC = ` empty and sets `NAME = UmmItOS vX.Y.Z`.
- Edit only `MAJOR`, `MINOR`, `PATCH`, `RC` and `NAME`.
- In `README.md`, point the "**Latest release:**" line at the new tag (link text and URL), so it lands in the same commit.

## 3. Commit on the release branch

(GPG-signed through the git config, `commit.gpgsign`), push the branch and open the pull request.
```sh
git commit -am "UmmItOS vX.Y.Z"
git push -u origin release/vX.Y.Z
gh pr create --title "UmmItOS vX.Y.Z" --body-file <pr.md>
```
The hook refuses that first commit unless `/iso-test` (a full run) and `/archinstall-test` (static, standard and luks) passed, and `/maintain-iso-test` and `/maintain-archinstall` each ended `clean`, on the files the release ships. Run them on the branch before it, commit any fix (a fix changes the files, so run the affected ones again), then bump.
The body follows `.github/pull_request_template.md` with "Tested on my system" ticked. The owner merges it; never merge it yourself.

## 4. Write the release note

Write it in a scratch file, never in the repo. Base it on `git log --format=%s vPREV..origin/master`, and follow the layout of the earlier releases (`gh release view vPREV`):
- one short summary paragraph
- `## New`, grouped by area: each item gets its own `###` heading and a plain paragraph under it, not a bold label. A one-line item stays a plain bullet
- `## Security`
- `## Fixes`
- `## Install notes`:
  - new packages (`git diff vPREV origin/master -- install/packages_*`)
  - new submodules (`.gitmodules`)
  - new shortcuts (`configs/hypr/hyprland/shortcuts.lua`)
  - anything a user must run again
- `**Full Changelog**: https://github.com/UmmItOS/UmmItOS/compare/vPREV...vX.Y.Z`

## 5. After the merge, tag the merged commit and publish

Check that `origin/master` now carries the bump before tagging it (the tag is GPG-signed through `tag.gpgsign`).
```sh
git fetch origin
git show origin/master:VERSION | grep -x "NAME = UmmItOS vX.Y.Z"
git tag -s vX.Y.Z origin/master -m "UmmItOS vX.Y.Z"
git tag -v vX.Y.Z    # must say "Good signature"
git push origin vX.Y.Z
gh release create vX.Y.Z --title vX.Y.Z --notes-file <note.md> --verify-tag --latest
```
Add `--prerelease` for a release candidate only if you want it marked as one; the rcs so far were published as normal releases.

## 6. Check it

Run `gh release list -L 2`. Fix the wording later with `gh release edit vX.Y.Z --notes-file <note.md>`.

## 7. Clean up the branches

After every release, run `.claude/skills/release/cleanup.sh X.Y.Z` (use `--dry-run` first to see what it would do). It:
- refuses unless `origin/master` already carries `NAME = UmmItOS vX.Y.Z`;
- deletes `release/vX.Y.Z` on the remote and locally;
- lists any local branch that holds commits origin lacks, and stops before the reflog and prune if there is one.

When it stops, decide each listed branch (push it, open a pull request, or delete it), then run the script again. Only when no branch is listed does it expire the reflog (`git reflog expire --expire=now --all`) and prune unreachable objects (`git gc --prune=now`). Those commands remove what no branch or tag still reaches, so the guard is what keeps unpushed work safe.
