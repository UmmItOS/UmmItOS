---
name: full-test
description: Run all four UmmItOS test gates in order - /iso-test, /archinstall-test --all, /maintain-iso-test, /maintain-archinstall - and report them in one table. Use after every new change, once its pull request is open, without being asked; whenever the owner says test, test it, test that PR, or before a release, and for /full-test.
---

# Full test

"Test" in this repo means these four, not one. Each has its own skill; this file only fixes the order, the setup and the report. The release commit is refused until all four have a passing record on the current input files (`.claude/hooks/testgate.py`, CLAUDE.md Rules), so running them one at a time later costs the same hours.

## Before the first run

1. Commit everything the tests read. They refuse a dirty tree, and each records a hash of the committed input files. A change to those files after a run makes that run's record stale.
2. `docker info` works, `/dev/kvm` is writable, and nothing is running: `ps -eo pid,args | grep -E 'qemu-system|iso-test\.sh|archinstall-test\.sh|vm\.sh' | grep -v grep`. Stop only what you started, by pid or with `vm.sh down`, never by matching a command line.
3. `configs/quickshell/resources` is not empty. In a fresh worktree run `git submodule update --init`.
4. Work in the checkout under test. Do not edit `iso/`, `configs/`, `script/`, `install/archinstall`, `install/packages_main`, `install/copy-config.sh`, `.claude/skills/verify-ummitos/scripts`, `.claude/skills/iso-test` or `.claude/skills/archinstall-test` while a run is going.

## Order

They share KVM, QEMU and ports, so one at a time, each with `run_in_background` and no polling. Read each report when its notification arrives.

1. `/iso-test` (full, about 45 minutes). It builds the ISO that step 3 needs.
2. `/archinstall-test --all` (static, then standard, then luks; about 70 minutes). It erases the test disk in `~/.local/state/verify-ummitos/vm`.
3. `/maintain-iso-test`. Needs the ISO from step 1 and no QEMU running.
4. `/maintain-archinstall`. Its live pass is `--static`; it does not start a VM.

Stop at the first FAIL: report it with its detail and do not run the rest on a known-broken tree, unless the owner says to go on. A `--skip-boot` or `--iso` run records nothing, so it does not count as a step.

## Report

One table, one row per test: result (`PASS n/n`, `FAIL`, `clean`, `changed`, `blocked`, or `not run`), and the report path. Say plainly what was not run and why. A `maintain-*` record is the agent's own word, so say that too. Never call the tree tested while any row is not a pass.

## Limits

- A QML change still needs `verify-ummitos` on screen; these four do not look at the shell.
- A docs-only or hook-only change touches none of their inputs and does not need a rerun: the records stay valid for the same input files. Say which inputs changed before deciding to skip, and skip only a test whose inputs did not change.
