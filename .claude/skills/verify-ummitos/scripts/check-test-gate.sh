#!/usr/bin/env bash
# shellcheck disable=SC2015,SC2016
# The release commit (the one that changes VERSION) needs passing /iso-test and /archinstall-test runs
# and a clean /maintain-iso-test and /maintain-archinstall, all on the current input files.

repo=$(cd "$(dirname "$0")/../../../.." && pwd)
failed=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1; got: $2"; failed=1; }

s=$(mktemp -d) && trap 'rm -rf "$s"' EXIT
git init -q -b work "$s"
mkdir -p "$s/.claude/hooks" "$s/iso" "$s/configs" "$s/script" "$s/install/archinstall" "$s/.claude/skills/verify-ummitos/scripts" "$s/.claude/skills/iso-test"
cp "$repo/.claude/hooks/lint.py" "$repo/.claude/hooks/testgate.py" "$s/.claude/hooks/"
echo iso/out/ > "$s/.gitignore"
echo a > "$s/configs/a.qml"; echo b > "$s/iso/b"; echo c > "$s/install/archinstall/c"; echo 1 > "$s/VERSION"; echo t > "$s/.claude/skills/iso-test/SKILL.md"
git -C "$s" add -A && git -C "$s" -c user.name=t -c user.email=t@t commit -q -m init

hook() { # command; sets rc and msg
	msg=$(jq -n --arg c "$1" --arg d "$s" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' | python3 "$s/.claude/hooks/lint.py" --hook 2>&1 > /dev/null)
	rc=$?
}
run() { # name, counts line, modes: a finished run, as the test scripts record it
	mkdir -p "$s/iso/out/$1"
	echo "$2" > "$s/iso/out/$1/report.txt"
	python3 "$s/.claude/hooks/testgate.py" record "${1%%-2*}" --report "$s/iso/out/$1/report.txt" --modes "$3"
}
maint() { (cd "$s" && python3 .claude/hooks/testgate.py maintained "$1" --outcome "$2"); }
both() { # a clean maintain run of each
	maint maintain-iso-test clean
	maint maintain-archinstall clean
}
release() { echo "$1" > "$s/VERSION"; git -C "$s" add VERSION; hook 'git commit -m "chore(release): bump"'; }
blocked() {
	((rc == 2)) && [[ $msg == *"$2"* ]] && ok "blocked: $1" || no "blocked: $1" "exit $rc, message '$msg'"
}
allowed() { ((rc == 0)) && ok "allowed: $1" || no "allowed: $1" "exit $rc, message '$msg'"; }
commit_all() { git -C "$s" add -A && git -C "$s" -c user.name=t -c user.email=t@t commit -q -m "$1"; }

echo x > "$s/README"; git -C "$s" add README; hook 'git commit -m "docs: x"'
allowed 'a commit that does not stage VERSION, with no test run at all'
git -C "$s" reset -q README; rm "$s/README"

release 2
blocked 'a release commit with no run at all' '/iso-test'
blocked 'the same, naming the install test' '/archinstall-test'
blocked 'the same, naming the ISO maintenance' '/maintain-iso-test'
blocked 'the same, naming the install maintenance' '/maintain-archinstall'

run iso-test-20260101-000000 'iso-test: 40 passed, 0 failed; report in x' full
run archinstall-test-20260101-000000 'archinstall-test: 27 passed, 0 failed; report in x' static,standard,luks
release 3
blocked 'both tests passed but neither maintenance ran' '/maintain-iso-test'
both
release 3
allowed 'both tests passed and both maintenance runs are clean'

git -C "$s" reset -q VERSION; echo doc > "$s/NOTES"; commit_all 'docs: notes'
release 4
allowed 'a docs-only commit after the passing runs'

git -C "$s" reset -q VERSION; echo changed > "$s/.claude/skills/iso-test/SKILL.md"; commit_all 'fix: the ISO test itself'
release 44
blocked 'the ISO test changed after the maintenance ran' '/maintain-iso-test'
git -C "$s" reset -q VERSION; maint maintain-iso-test changed; maint maintain-iso-test blocked
release 444
blocked 'a maintenance run that changed or was blocked does not count' '/maintain-iso-test'
git -C "$s" reset -q VERSION; maint maintain-iso-test clean
release 4444
allowed 'a clean maintenance run after that change'
git -C "$s" reset -q VERSION

echo changed > "$s/configs/a.qml"; commit_all 'fix: a'
release 5
blocked 'an ISO input changed after the runs' '/iso-test'
git -C "$s" reset -q VERSION; echo changed > "$s/install/archinstall/c"; commit_all 'fix: c'
release 55
blocked 'an install file changed after the runs' '/archinstall-test'
git -C "$s" reset -q VERSION

run iso-test-20260102-000000 'iso-test: 39 passed, 1 failed; report in x' full
run archinstall-test-20260102-000000 'archinstall-test: 27 passed, 0 failed; report in x' static,standard
both
release 6
blocked 'a failed run does not count' '/iso-test'
blocked 'a run without luks does not count' 'luks'
git -C "$s" reset -q VERSION

run iso-test-20260103-000000 'iso-test: 40 passed, 0 failed; report in x' full
run archinstall-test-20260103-000000 'archinstall-test: 27 passed, 0 failed; report in x' luks
run archinstall-test-20260103-000001 'archinstall-test: 27 passed, 0 failed; report in x' static,standard
release 7
allowed 'separate passing runs of the modes add up'

git -C "$s" reset -q VERSION; echo 8 > "$s/VERSION"
hook 'git commit -am "UmmItOS v8"'
allowed 'the release skill commit (-am, VERSION not staged) when the runs passed'
echo 9 > "$s/configs/a.qml"; commit_all 'fix: late'; echo 10 > "$s/VERSION"
hook 'git commit -am "UmmItOS v10"'
blocked 'the same -am commit after a shipped file changed' '/iso-test'

grep -q 'testgate.py" record iso-test .*--modes full' "$repo/.claude/skills/iso-test/scripts/iso-test.sh" && grep -q 'if ((boot && !${#given}))' "$repo/.claude/skills/iso-test/scripts/iso-test.sh" && ok 'iso-test records only a full run from HEAD (no --skip-boot, no --iso)' || no 'iso-test records only a full run from HEAD' 'the record line or its condition is gone'
for k in iso-test archinstall; do
	grep -q "testgate.py maintained maintain-$k --outcome" "$repo/.claude/skills/maintain-$k/SKILL.md" && ok "maintain-$k tells the agent to record its outcome" || no "maintain-$k records its outcome" 'the record step is gone from its SKILL.md'
done

exit "$failed"
