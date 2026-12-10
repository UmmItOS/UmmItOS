#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2015 # The commands are data in single quotes; ok and no never fail, so A && ok || no is safe.
# check-hook-zsh.sh: the PreToolUse hook (.claude/hooks/lint.py --hook) refuses Bash commands that zsh reads differently
# from bash. The login shell here is zsh, and "$c:script" there is a history modifier, not "the variable c, a colon, script".
# The bad commands are ones an agent really ran in this repo and got "bad substitution" from.
# It also refuses pkill and pgrep with -f, which matched the agent's own shell three times.
# Usage: check-hook-zsh.sh   (exit 0 = holds)

repo=$(cd "$(dirname "$0")/../../../.." && pwd)
failed=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1; got: $2"; failed=1; }

# <tool name> <command>: the hook's exit code, and its message on stderr in $msg.
hook() {
	msg=$(jq -n --arg t "$1" --arg c "$2" --arg d "$repo" '{tool_name: $t, tool_input: {command: $c}, cwd: $d}' | python3 "$repo/.claude/hooks/lint.py" --hook 2>&1 > /dev/null)
	return $?
}
refused() { # <name> <command>
	hook Bash "$2"
	local rc=$?
	if ((rc == 2)) && [[ $msg == *zsh* && $msg == *'${'* ]]; then ok "refused: $1"; else no "refused: $1" "exit $rc, message '$msg'"; fi
}
refused_kill() { # <name> <command>
	hook Bash "$2"
	local rc=$?
	if ((rc == 2)) && [[ $msg == *stop.sh* ]]; then ok "refused: $1"; else no "refused: $1" "exit $rc, message '$msg'"; fi
}
allowed() { # <name> <command> [tool]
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

# What the hook did before still holds: no commit on master.
branch=$(git -C "$repo" branch --show-current)
if [[ $branch == master ]]; then
	hook Bash 'git commit -m x'
	(($? == 2)) && ok 'still refuses a commit on master' || no 'still refuses a commit on master' "$msg"
fi
exit "$failed"
