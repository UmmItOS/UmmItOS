#!/usr/bin/env bash
# Cleans up after a release: the release branch on the remote and locally, then the reflog and unreachable objects.
# Usage: cleanup.sh [--dry-run] X.Y.Z
set -euo pipefail

dry=0
if [[ ${1:-} == --dry-run ]]; then dry=1; shift; fi
v=${1:?usage: cleanup.sh [--dry-run] X.Y.Z}
branch=release/v$v

run() {
    if ((dry)); then echo "would run: $*"; else "$@"; fi
}

git fetch -q --prune origin
version=$(git show origin/master:VERSION)
grep -qx "NAME = UmmItOS v$v" <<<"$version" \
    || { echo "cleanup: origin/master does not carry v$v yet; merge the release first" >&2; exit 1; }

if git ls-remote --exit-code --heads origin "$branch" >/dev/null 2>&1; then
    run git push origin --delete "$branch"
else
    echo "no remote $branch"
fi
if git rev-parse -q --verify "refs/heads/$branch" >/dev/null; then
    run git branch -D "$branch"
else
    echo "no local $branch"
fi

# A branch with commits that origin does not have may hold work. Prune only when none does.
hold=()
while read -r b; do
    [[ $b == master ]] && continue
    if git rev-parse -q --verify "refs/remotes/origin/$b" >/dev/null; then
        n=$(git rev-list --count "origin/$b..$b")
    else
        n=$(git rev-list --count "origin/master..$b")
    fi
    ((n == 0)) || hold+=("$b ($n commit(s) not on origin)")
done < <(git branch --format='%(refname:short)')

if ((${#hold[@]})); then
    echo "cleanup: not pruning the reflog; these branches hold commits origin lacks:"
    printf '  %s\n' "${hold[@]}"
    exit 0
fi

run git reflog expire --expire=now --all
run git gc --prune=now
echo "cleanup of v$v done"
