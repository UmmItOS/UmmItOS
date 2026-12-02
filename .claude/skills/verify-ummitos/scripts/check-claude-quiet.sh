#!/usr/bin/env bash
# shellcheck disable=SC2015 # ok and no never fail, so A && ok || no is safe.
# check-claude-quiet.sh: what the Claude usage card runs on its own, measured with strace on the verify stack.
# Nothing may repeat: it reads when the status line has written, and never runs claude or looks for processes.
# Usage: check-claude-quiet.sh   (exit 0 = holds; takes about 3 minutes; needs strace, bwrap, jq)

V=$(cd "$(dirname "$0")" && pwd)
failed=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1; got: $2"; failed=1; }
is() { [[ $2 == "$3" ]] && ok "$1" || no "$1" "$3"; }
most() { (($3 <= $2)) && ok "$1" || no "$1" "$3 times"; }

"$V/up.sh" > /dev/null || exit 2
trap '"$V/down.sh" > /dev/null' EXIT
# shellcheck disable=SC1091
source "$V/env.sh"
home=$STACK/home
log=$STACK/execs
db=$home/.local/state/ummitos/claude-usage.db
mkdir -p "$home/.config/ummitos" "$home/.local/bin"
printf '#!/bin/sh\nexit 0\n' > "$home/.local/bin/claude"
chmod +x "$home/.local/bin/claude"

# <card 0|1> <seconds to settle>: a machine where nothing of the card exists yet.
start() {
	"$V/stop.sh" qs KILL > /dev/null
	sleep 1
	rm -rf "$log" "$home/.claude" "$home/.local/state/ummitos"
	printf 'claude=%s\nweather=0\n' "$1" > "$home/.config/ummitos/desktop.conf"
	in_stack sh -c 'exec setsid "$@"' sh strace -f -qq -s 300 -e trace=execve -o "$log" \
		bwrap --dev-bind / / --ro-bind /dev/null /usr/bin/claude qs -c "$CONFIG_ID" > "$STACK/watch.out" 2>&1 &
	sleep "$2"
	grep -q 'Configuration Loaded' "$STACK/watch.out" && ok "the shell ran (card=$1)" || no "the shell ran (card=$1)" 'it never loaded'
}
script_runs() { grep -c 'execve("[^"]*claude-statusline.sh", \[' "$log"; }
reads() { grep 'execve("[^"]*sqlite3", ' "$log" | grep claude-usage.db | grep -c ' = 0'; }
looks() { grep 'execve("[^"]*pgrep", ' "$log" | grep '"claude"' | grep -c ' = 0'; }
claude_runs() { grep 'execve("[^"]*/claude", ' "$log" | grep -c ' = 0'; }
# What Claude Code hands its status line after a reply: <five percent>
reply() {
	local n
	n=$(date +%s)
	in_stack bash -c "echo '{\"session_id\":\"a\",\"rate_limits\":{\"five_hour\":{\"used_percentage\":$1,\"resets_at\":$((n + 8000))}}}' | '$REPO/script/misc/claude-statusline.sh'" > /dev/null
}

start 0 50
is 'card off: the card script is never run' 0 "$(script_runs)"
is 'card off: the usage file is never read' 0 "$(reads)"
is 'card off: nothing looks for claude' 0 "$(looks)"

start 1 45
is 'on, idle: claude is never run' 0 "$(claude_runs)"
is 'on, idle: nothing looks for claude' 0 "$(looks)"
most 'on, idle: set up and looked for at start only' 3 "$(script_runs)"
before=$(reads)
most 'on, idle: no reading again and again' 2 "$before"
reply 11
sleep 8
after=$(reads)
((after > before)) && ok 'a reply makes the card read' || no 'a reply makes the card read' "$before then $after"
most 'a reply is read once or twice, not polled' 2 $((after - before))
sleep 30
is 'after the reply it is quiet again' "$after" "$(reads)"
reply 12
sleep 8
(($(reads) > after)) && ok 'the next reply too' || no 'the next reply too' "$(reads)"
rm -f "$db"
sleep 2
before=$(reads)
reply 13
sleep 8
(($(reads) > before)) && ok 'still watching after the file is wiped' || no 'still watching after the file is wiped' "$(reads)"
is 'still never ran claude' 0 "$(claude_runs)"
exit "$failed"
