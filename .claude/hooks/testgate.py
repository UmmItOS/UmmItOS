#!/usr/bin/env python3
"""Proof that /iso-test and /archinstall-test passed on the files a release ships.

    testgate.py record iso-test --report FILE --modes full
    testgate.py record archinstall-test --report FILE --modes static,standard,luks

`record` writes result.json beside the report. lint.py calls release_problems() before a commit that stages VERSION.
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

INPUTS = {
    "iso-test": ["iso", "configs", "script", "install/packages_main", "install/copy-config.sh"],
    "archinstall-test": ["install/archinstall", "install/packages_main", ".claude/skills/verify-ummitos/scripts"],
}
MODES = {"iso-test": {"full"}, "archinstall-test": {"static", "standard", "luks"}}
COUNTS = re.compile(r"(\d+) passed, (\d+) failed")
LISTING = "--format=%(objectname) %(path)"


def git(root, *args):
    return subprocess.run(["git", "-C", root, *args], capture_output=True, text=True).stdout


def digest(root, test, staged):
    """Hash of the input files' contents and paths, in the index (staged) or in HEAD."""
    cmd = ["ls-files", LISTING] if staged else ["ls-tree", "-r", LISTING, "HEAD"]
    return hashlib.sha256(git(root, *cmd, "--", *INPUTS[test]).encode()).hexdigest()


def record(root, test, report, modes):
    last = open(report).read().strip().splitlines()[-1]
    m = COUNTS.search(last)
    passed, failed = (int(m.group(1)), int(m.group(2))) if m else (0, 1)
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
    with open(os.path.join(os.path.dirname(report), "result.json"), "w") as f:
        json.dump(data, f, indent=2)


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
    p.add_argument("action", choices=["record"])
    p.add_argument("test", choices=sorted(INPUTS))
    p.add_argument("--report", required=True)
    p.add_argument("--modes", required=True)
    a = p.parse_args()
    root = git(os.path.dirname(os.path.abspath(a.report)), "rev-parse", "--show-toplevel").strip()
    record(root, a.test, a.report, a.modes.split(","))


if __name__ == "__main__":
    sys.exit(main())
