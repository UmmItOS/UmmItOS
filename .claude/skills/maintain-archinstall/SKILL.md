---
name: maintain-archinstall
description: Use when the user types /maintain-archinstall, after install/archinstall changes, or when archinstall or the ISO changes and the archinstall-test may be stale.
---

# Maintain the archinstall test

The archinstall test (`.claude/skills/archinstall-test/`) checks the installer's archinstall path against the pinned ISO. The installer, the pin and the VM driver move on their own, so its expectations rot. This skill is the upkeep loop: it reads the sources, reconciles them with the test's expectations, runs the test's static mode, and ships at most one PR of proven corrections to the test.

## Outcomes

Pick one, and say which:

- **clean**: every install step has an expectation, every expectation has a step, the static mode passes, and nothing needs changing. No branch, no PR. Name the VM modes that were not run.
- **changed**: one PR ships proven corrections to the test's own folder.
- **blocked**: the target is missing, the static mode cannot run, or a proven fix could not ship safely. Say exactly what blocked it.

## Edit scope

Only `.claude/skills/archinstall-test/` may be edited, and only when a fix is needed there. Everything else is read-only in this run:

- `install/archinstall/**` is product code. A bug there is reported, never fixed here.
- `.claude/skills/verify-ummitos/scripts/install-vm.sh`, `vm.sh`, `install-e2e-config.py`, `install-vm-serial.py` and `features/install-e2e.md` belong to verify-ummitos. Drift there is reported, not edited.
- Never start a VM, and never run `vm.sh`, `install-vm.sh`, `archinstall`, `iso/build.sh` or `.claude/skills/iso-test` in this run unless the user asks for it by name.

## Sources

Read these in pass 2, by path, so none is missed:

- `install/archinstall/install.sh`: the entry point, the disk-setup choice (standard or full encryption), and the `UMMITOS_BASE` default.
- `install/archinstall/config.json`: the standard config. `"version"` (line 2) is the archinstall config version, and `custom_commands` (lines 25 onward) run in the chroot.
- `install/archinstall/config-luks.json`: the full-encryption config, with `pre_mounted_config` and `custom_commands`.
- `install/archinstall/luks-disk.sh` and `luks-grub.sh`: partitioning, LUKS, and GRUB with the unlock prompt.
- `install/archinstall/first-boot.sh` and `ummitos-first-boot.service`: what runs at first boot.
- `.claude/skills/verify-ummitos/scripts/install-vm.sh` lines 4 to 6: the pinned ISO name, sha256 and mirror. The archinstall version is the one that ISO ships (`features/install-e2e.md` records archinstall 4.5 for 2026.12.01). No separate archinstall pin exists.
- `.claude/skills/verify-ummitos/scripts/vm.sh` lines 58 and 59: the plain and luks archinstall invocations the VM runs.
- `.claude/skills/verify-ummitos/features/install-e2e.md`: the measured facts about the ISO.
- `.claude/skills/verify-ummitos/scripts/check-archinstall-config.mjs`: the config key check, which the test may reuse.

## Pass

0. **Locate the target.** The target is `.claude/skills/archinstall-test/`. If the folder or its SKILL.md is missing, stop: outcome `blocked`, reason "target absent at pass 0". Do not create a stub. Do not choose another skill.

1. **Index hygiene.** Read the target's SKILL.md table and glob its folder. Every table row must name a file that exists, every script in the folder must appear in the table, and no reference may point at a removed path or flag. Fix only inside the target's folder.

2. **Source wave.** Read every path under Sources and list each install step (disk choice, partitioning, LUKS, archinstall run, custom commands, first boot, GRUB) with the expectation the target makes about it. Flag any step with no expectation and any expectation with no step. For large reads, read-only subagents are fine; keep the reconciliation in the main thread. Also flag any hardcoded `raw.githubusercontent.com/.../master` URL: these fetch master, not the checkout under test (`install.sh:5`, `config.json:26-27`, `config-luks.json:26-29`).

3. **Reconcile.** For each drift item, cite `file:line` for the source and for the expectation. Check the ISO pin against the config's `"version"` and against what the target claims. Spot-check the citations; do not re-prove the clean ones.

4. **Live pass.** Required even when the sources look clean. Run the target's wrapper with `--static`, as its SKILL.md names the path, and record every PASS and FAIL line verbatim. If the wrapper is missing or `--static` does not exist, the outcome is `blocked`. Do not run the VM modes. List which ones the user would need to ask for: `vm.sh install` (standard config) and `vm.sh install luks` (full encryption). Say plainly that these were not run, because the install path is only proven by them.

5. **Triage.** Wrong expectation, or the config changed and the expectation did not follow: fix the target's text or script, inside its folder only. A product bug in `install/archinstall` or the hardcoded `master` URLs: report it under "product gap", and keep it out of this change. Drift in verify-ummitos files: report it, do not edit it. Any fix to the target's scripts is re-run with `--static` before it ships.

6. **Ship or stop.** For `changed`: one branch off `master` (for example `chore/maintain-archinstall-test`), one commit with a Conventional Commits message, and one pull request opened with `gh pr create` ready for review, not a draft. Never push to `master`, never merge. The PR title is `type(scope): subject`. The body is at most 40 lines with these `##` headings in order, empty ones dropped: `Why`, `What changed`, `Scope`, `Tradeoffs`, `Blast Radius`, `Verification`. Tick "Tested on my system" only if the static run passed. Put the static run's full output in a file or PR comment and link it. For `clean` or `blocked`: no branch, no PR, report the outcome and the coverage honestly.

7. **Record the outcome.** The release commit is refused unless this skill ended `clean` on the current files, so run it on a committed HEAD, then: `python3 .claude/hooks/testgate.py maintained maintain-archinstall --outcome clean|changed|blocked`. It writes a git-ignored file under `iso/out/`, not a change to the repo. Only `clean` counts, and it counts only until `install/archinstall/`, `install/packages_main`, `.claude/skills/verify-ummitos/scripts/` or `.claude/skills/archinstall-test/` change. The skill has no script, so this record is the agent's own word.

Keep the run notes (expectations checked, drift, static output, outcome) in the scratch folder, and do not commit them.

## Report

Name the outcome as one word, then list: the files written, the pass list with what each found, the static run's PASS and FAIL lines, the VM modes not run, the product gaps found, and the PR link if one was made.
