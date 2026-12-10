#!/usr/bin/env bash
# release.sh on a scratch repo: it picks the newest vX.Y.Z (by number, not text), ignores -rc and other tags,
# moves a clone onto it, and refuses a folder that is not a clone.
set -u
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
rel=$root/script/misc/release.sh
failed=0
ok() { echo "ok   $*"; }
fail() { echo "FAIL $*"; failed=1; }
check() {
	if [[ $2 == "$3" ]]; then ok "$1"; else fail "$1: got '$2', want '$3'"; fi
}
# The owner's git config signs tags and commits, which a scratch repo has no key for.
g() { git -c user.email=t@example.com -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp" || exit 1
g init -q origin
cd origin || exit 1
g commit -q --allow-empty -m a
g tag v1.2.0
g commit -q --allow-empty -m b
g tag v1.10.0
g tag v1.10.1-rc1
g tag nonsense
cd ..
g clone -q origin clone

check "the newest release is by number, not text" "$("$rel" latest clone)" v1.10.0
g -C clone checkout -q v1.2.0
"$rel" update clone
check "update lands on the newest release" "$(git -C clone rev-parse HEAD)" "$(git -C origin rev-parse v1.10.0)"

(cd origin && g commit -q --allow-empty -m c && g tag v1.11.0)
check "latest without --fetch reads what the clone has" "$("$rel" latest clone)" v1.10.0
check "latest --fetch reads the remote's tags" "$("$rel" latest clone --fetch)" v1.11.0

"$rel" update /no/such/folder 2> /dev/null
check "a folder that is not a clone is refused" "$?" 2

echo local > clone/local.txt
g -C clone add local.txt
g -C clone commit -q -m local
g -C clone checkout -q HEAD~1
"$rel" update clone
check "update works from a commit that is no release" "$(git -C clone rev-parse HEAD)" "$(git -C origin rev-parse v1.11.0)"

exit $failed
