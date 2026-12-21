#!/usr/bin/env python3
"""Proof that /iso-test and /archinstall-test passed on the files a release ships.

    testgate.py record iso-test --report FILE --modes full
    testgate.py record archinstall-test --report FILE --modes static,standard,luks
    testgate.py maintained maintain-iso-test --outcome clean|changed|blocked

`record` writes result.json beside the report; `maintained` writes one under iso/out. lint.py calls release_problems() before a commit that stages VERSION.
"""
import argparse
import datetime
import glob
import hashlib
import json
import os
import re
import subprocess
import sys

ISO = ["iso", "configs", "script", "install/packages_main", "install/copy-config.sh"]
ARCH = ["install/archinstall", "install/packages_main", ".claude/skills/verify-ummitos/scripts"]
INPUTS = {
    "iso-test": ISO,
    "archinstall-test": ARCH,
    "maintain-iso-test": [*ISO, ".claude/skills/iso-test", ".claude/rules/iso.md"],
    "maintain-archinstall": [*ARCH, ".claude/skills/archinstall-test"],
}
MODES = {"iso-test": {"full"}, "archinstall-test": {"static", "standard", "luks"}, "maintain-iso-test": {"clean"}, "maintain-archinstall": {"clean"}}
COUNTS = re.compile(r"(\d+) passed, (\d+) failed")
LISTING = "--format=%(objectname) %(path)"


def git(root, *args):
    return subprocess.run(["git", "-C", root, *args], capture_output=True, text=True).stdout


def digest(root, test, staged):
    """Hash of the input files' contents and paths, in the index (staged) or in HEAD."""
    cmd = ["ls-files", LISTING] if staged else ["ls-tree", "-r", LISTING, "HEAD"]
    return hashlib.sha256(git(root, *cmd, "--", *INPUTS[test]).encode()).hexdigest()


def write(root, test, folder, modes, passed, failed):
    data = {
        "test": test,
        "modes": modes,
        "digest": digest(root, test, staged=False),
        "head": git(root, "rev-parse", "HEAD").strip(),
        "passed": passed,
        "failed": failed,
        "ok": failed == 0 and passed > 0,
        "finished": datetime.datetime.now().isoformat(timespec="seconds"),
    }
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, "result.json"), "w") as f:
        json.dump(data, f, indent=2)


def record(root, test, report, modes):
    m = COUNTS.search(open(report).read().strip().splitlines()[-1])
    passed, failed = (int(m.group(1)), int(m.group(2))) if m else (0, 1)
    write(root, test, os.path.dirname(report), modes, passed, failed)


def maintained(root, test, outcome):
    """The maintain skills have no script: the agent that ran one records its outcome; only clean counts."""
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    write(root, test, os.path.join(root, "iso", "out", f"{test}-{stamp}"), [outcome], int(outcome == "clean"), int(outcome != "clean"))


def worktrees(root):
    paths = [l[9:] for l in git(root, "worktree", "list", "--porcelain").splitlines() if l.startswith("worktree ")]
    return paths or [root]


def release_problems(root):
    """Messages when this commit changes VERSION (staged, or by -a) and a test has no passing run on the current input files."""
    if "VERSION" not in git(root, "diff", "HEAD", "--name-only").split():
        return []
    results = []
    for wt in worktrees(root):
        for path in glob.glob(os.path.join(wt, "iso", "out", "*", "result.json")):
            try:
                results.append(json.load(open(path)))
            except (OSError, ValueError):
                pass
    problems = []
    for test, wanted in MODES.items():
        want = digest(root, test, staged=True)
        have = {mode for r in results if r.get("test") == test and r.get("ok") and r.get("digest") == want for mode in r.get("modes", [])}
        if wanted - have:
            problems.append(f"lint: /{test} has no passing run on the files this release ships (missing: {', '.join(sorted(wanted - have))}). "
                            f"Run /{test}, fix any FAIL, commit, then bump VERSION (CLAUDE.md, Rules).")
    return problems


def main():
    p = argparse.ArgumentParser()
    p.add_argument("action", choices=["record", "maintained"])
    p.add_argument("test", choices=sorted(INPUTS))
    p.add_argument("--report")
    p.add_argument("--modes")
    p.add_argument("--outcome", choices=["clean", "changed", "blocked"])
    a = p.parse_args()
    if a.action == "record" and a.report and a.modes:
        root = git(os.path.dirname(os.path.abspath(a.report)), "rev-parse", "--show-toplevel").strip()
        record(root, a.test, a.report, a.modes.split(","))
    elif a.action == "maintained" and a.outcome:
        maintained(git(os.getcwd(), "rev-parse", "--show-toplevel").strip(), a.test, a.outcome)
    else:
        p.error("record needs --report and --modes; maintained needs --outcome")


if __name__ == "__main__":
    sys.exit(main())
