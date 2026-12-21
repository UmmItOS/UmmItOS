---
name: maintain-iso-test
description: "Use when the user types /maintain-iso-test, after iso/ or the ISO inputs change, or when iso/README.md or the ISO build changes and iso-test may be stale. Keeps the iso-test skill's expectations, scripts and README claims in step, with at most one PR of proven corrections."
disable-model-invocation: true
---

# Maintain the ISO test

The live ISO has promises in three places: `iso/README.md`, the ISO rule in `.claude/rules/iso.md`, and the build (`iso/build.sh` and the files it reads). `iso-test` checks them. This skill keeps that check honest when those change. The unit of rigor is the promise: every promise is either checked by a named line of `iso-test` or recorded as unchecked.

Target: `.claude/skills/iso-test/` (its SKILL.md, `scripts/iso-test.sh`, `scripts/image-checks.sh`, `scripts/live-checks.py`). Sources it reads: `iso/README.md`, `iso/build.sh`, `iso/profiledef.sh`, `iso/airootfs/**`, `iso/copy-list`, `install/packages_main`, `install/copy-config.sh`, `.claude/rules/iso.md`, and the sync check at `.claude/skills/sync-iso/scripts/sync-check.sh`.

## Outcomes

Pick one, and say which:

- **clean**: every promise has a check or a recorded reason for none, the live pass ran, and nothing needs changing. No branch, no PR.
- **changed**: the live pass ran, and one PR ships proven corrections to the target.
- **blocked**: the live pass could not run, or a proven fix could not ship safely. Say exactly what blocked it.

## Edit scope

Edit only this skill's folder (`.claude/skills/maintain-iso-test/`). A correction to the target is allowed only in the target's own folder (`.claude/skills/iso-test/`), and only for a clear bug in a script you can verify by reading. Never edit product code, `iso/`, `iso/README.md` or `.claude/rules/iso.md` in a run: a promise the ISO no longer meets is a product gap, to report. A promise the README words wrongly is doc drift, to report too.

Never build or boot during a run. Do not run `iso/build.sh`, start a VM or qemu, run archinstall or `install-vm.sh`, or start a server. The one permitted run of `iso-test` is pass 4, and only `--skip-boot`.

## Pass

0. **Locate the target.** Check that `.claude/skills/iso-test/` exists with its SKILL.md and scripts. If it is missing, stop and say so.

1. **Index hygiene.** Read the target's expectations table. Check that each row matches its script: every check the row names exists in the named script, and no script check is missing from the table. Check that every path and package name the scripts use still exists: each `iso/`, `configs/`, `script/` and `.claude/skills/` path, each OVMF firmware path, and each binary `live-checks.py` expects, mapped to a package in `install/packages_main` or `iso/packages.base`. Fix dead references and table mismatches in the target. Report anything else.

2. **Source wave.** List every promise in `iso/README.md` (the "Left out on purpose" list, the login and user lines, GPU, wallpaper, the build and its outputs) and in `.claude/rules/iso.md` (the inputs list, the FAIL-blocks-release rule). For each promise, find where `iso-test` checks it: `image-checks.sh`, `live-checks.py`, `sync-check.sh`, `iso-test.sh`, or `check-iso.sh`. Cite `file:line`. If nothing checks it, record that it is unchecked, with the reason it is hard or vague. Read the sources yourself; a subagent is optional, not required.

3. **Reconcile.** A promise with no check is a gap. A check with no promise is fine only if it is a real expectation of the ISO; say which. Write the gap list as `promise | checked by file:line | gap or none`.

4. **Live pass.** Required. Run only if an ISO exists in `iso/out/` and no other test is running:
   - Check for a run in progress: `ps -eo pid,args | grep -E 'qemu-system|iso-test\.sh' | grep -v grep`. If anything prints, do not run; the pass is `blocked` and the reason is the process.
   - Take the newest ISO the way `iso-test` does: `find iso/out -maxdepth 1 -name '*.iso' -printf '%T@ %p\n' | sort -rn | head -1`.
   - Run `.claude/skills/iso-test/scripts/iso-test.sh --skip-boot --iso <that ISO>` and report each PASS and FAIL line. The `--iso` form says HEAD is not checked; say so in the report.
   - Do not run the boot or the live session (no `--skip-boot`) in a maintenance run. That is the release gate, about 45 minutes, and it runs in its own session.
   - If no ISO exists or a run is active, say the live pass did not run and why. Then the outcome cannot be `clean` or `changed`.

5. **Triage.**
   - A promise with no check, where the ISO meets the promise: add a check to the target, in its own folder, and add its row to the table.
   - A check that is wrong (it passes or fails for the wrong reason): fix it in the target.
   - A product gap (the ISO does not meet a promise): report it, and keep it out of this change.
   - A doc drift in `iso/README.md` or `.claude/rules/iso.md`: report it for the owner.
   - A new check is unproven until it has run against an ISO. If the live pass did not run, a new check is part of a `blocked` outcome, not a `changed` one.

6. **Ship or stop.**
   - **changed**: put the corrections on one branch, off the base branch, and commit only the target folder's paths (`git add <paths>`, never `git add -A`). Re-read every changed file first. Run `shellcheck` and `bash -n` on each changed script, and `python3 -m py_compile` on each changed Python file. Open one pull request, ready for review, never a draft, titled `type(scope): subject`. Its body uses `## Why` first, then `## What changed`, `## Verification` (with the live pass output and the "Tested on my system" box ticked), and at most 40 lines. Never push the base branch. Never merge.
   - **clean** or **blocked**: no branch, no PR. Report the outcome, the gap list, what the live pass printed or why it did not run, and every file changed, left in the working tree.

7. **Record the outcome.** The release commit is refused unless this skill ended `clean` on the current files, so run it on a committed HEAD, then: `python3 .claude/hooks/testgate.py maintained maintain-iso-test --outcome clean|changed|blocked`. It writes a git-ignored file under `iso/out/`, not a change to the repo. Only `clean` counts, and it counts only until `iso/`, `configs/`, `script/`, the package lists, `.claude/skills/iso-test/` or `.claude/rules/iso.md` change. The skill has no script, so this record is the agent's own word.

Keep run notes (the gap list, the live output, the outcome) in the session scratch folder; do not commit them.
