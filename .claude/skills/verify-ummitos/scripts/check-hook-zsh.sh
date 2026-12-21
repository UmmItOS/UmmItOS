#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2015

repo=$(cd "$(dirname "$0")/../../../.." && pwd)
failed=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1; got: $2"; failed=1; }

hook() {
	msg=$(jq -n --arg t "$1" --arg c "$2" --arg d "$repo" '{tool_name: $t, tool_input: {command: $c}, cwd: $d}' | python3 "$repo/.claude/hooks/lint.py" --hook 2>&1 > /dev/null)
	return $?
}
refused() {
	hook Bash "$2"
	local rc=$?
	if ((rc == 2)) && [[ $msg == *zsh* && $msg == *'${'* ]]; then ok "refused: $1"; else no "refused: $1" "exit $rc, message '$msg'"; fi
}
refused_kill() {
	hook Bash "$2"
	local rc=$?
	if ((rc == 2)) && [[ $msg == *stop.sh* ]]; then ok "refused: $1"; else no "refused: $1" "exit $rc, message '$msg'"; fi
}
refused_add() {
	hook Bash "$2"
	local rc=$?
	if ((rc == 2)) && [[ $msg == *"git add each file by name"* ]]; then ok "refused: $1"; else no "refused: $1" "exit $rc, message '$msg'"; fi
}
allowed() {
	hook "${3:-Bash}" "$2"
	local rc=$?
	((rc == 0)) && ok "allowed: $1" || no "allowed: $1" "exit $rc, message '$msg'"
}

refused 'a ref with a variable path (the real "bad substitution")' 'git show "$c:script/$rel" | head -3'
refused 'the same inside $(...) and [[ ]]' '[[ $(git rev-parse "$c:script/$rel" 2>/dev/null) == "$h" ]] && echo same'
refused 'unquoted' 'echo $dir:tail'
refused 'in the body of an unquoted heredoc' $'cat <<EOF\nname=$pkg:version\nEOF'
refused 'after a pipe and a semicolon' 'ls | while read f; do echo $f:r; done'

refused_kill 'pkill -f on a command line (it killed the agent shell, exit 144)' "pkill -f 'http.server 8000'"
refused_kill 'pgrep -f after another option' 'pgrep -x -f install-vm-serial.py'
refused_kill 'the long form' 'pkill --full foo'
refused_kill 'inside $( ) like the original failure' 'p=$(pgrep -f http.server); kill "$p"'
refused_kill 'after if' 'if pgrep -f qs; then echo up; fi'
refused_add 'git add -A' 'git add -A'
refused_add 'git add --all' 'git add --all'
refused_add 'git add .' 'git add .'
refused_add 'a flag group with A' 'git add -Av'
refused_add 'A among files' 'git add foo.sh -A'
refused_add 'after &&' 'cd x && git add -A && git commit -m y'
refused_add 'with -C' 'git -C /tmp/r add .'
refused_add 'the glob' 'git add *'
allowed 'git add one file' 'git add .claude/hooks/lint.py'
allowed 'git add several named files' 'git add a.sh b.md'
allowed 'a dotfile is not .' 'git add .gitignore'
allowed 'git add -u is not the all flag' 'git add -u src'
allowed 'a commit message that names git add -A' 'git commit -m "docs: never git add -A, name each file"'
allowed 'git add -p' 'git add -p CLAUDE.md'
allowed 'a commit message that names it' 'git commit -m "fix(hook): refuse pkill and pgrep with -f"'
allowed 'pkill by exact name' 'pkill -x qs'
allowed 'pgrep by name' 'pgrep -c mkinitcpio'
allowed 'the words in single quotes' "echo 'do not pkill -f here'"
allowed 'braces end the name' 'git show "${c}:script/${rel}" | head -3'
allowed 'single quotes keep it literal' "echo '\$c:script'"
allowed 'a path list' 'PATH=$PATH:/opt/bin env true'
allowed 'a port' 'curl -s http://$host:8080/ping'
allowed 'awk in single quotes' "awk '{print \$1\":\"\$2}' file"
allowed 'a quoted heredoc is literal' $'cat <<\'EOF\'\n$c:script\nEOF'
allowed 'a colon then a variable' 'echo "a:$b and $c:$d"'
allowed 'a default value' 'echo "${x:-fallback}"'
allowed 'another tool is not checked' 'git show "$c:script"' Read

branch=$(git -C "$repo" branch --show-current)
if [[ $branch == master ]]; then
	hook Bash 'git commit -m x'
	(($? == 2)) && ok 'still refuses a commit on master' || no 'still refuses a commit on master' "$msg"
fi
exit "$failed"
