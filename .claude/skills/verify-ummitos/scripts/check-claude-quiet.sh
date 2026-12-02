#!/usr/bin/env bash
# shellcheck disable=SC2015 # ok and no never fail, so A && ok || no is safe.
# check-claude-quiet.sh: what the Claude usage card runs when nobody has Claude Code open, measured with strace
# on the verify stack. The shell gets its own process list, so a Claude Code on this machine is not seen.
# Usage: check-claude-quiet.sh   (exit 0 = holds; takes about 4 minutes; needs strace, bwrap, jq)

V=$(cd "$(dirname "$0")" && pwd)
failed=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1; got: $2"; failed=1; }
is() { [[ $2 == "$3" ]] && ok "$1" || no "$1" "$3"; }

"$V/up.sh" > /dev/null || exit 2
trap '"$V/down.sh" > /dev/null' EXIT
# shellcheck disable=SC1091
source "$V/env.sh"
home=$STACK/home
log=$STACK/execs
mkdir -p "$home/.config/ummitos" "$home/.local/bin" "$home/open"
printf '#!/bin/sh\necho %s\n' "'{\"loggedIn\":true,\"authMethod\":\"claude.ai\"}'" > "$home/.local/bin/claude"
chmod +x "$home/.local/bin/claude"
# A process that pgrep calls claude: what "open" looks like.
cp "$(command -v sleep)" "$home/open/claude"

# <card 0|1> <seconds until "Claude Code" opens, or none> <seconds to watch>
watch() {
	"$V/stop.sh" qs KILL > /dev/null
	sleep 1
	rm -rf "$log" "$home/.claude"
	printf 'claude=%s\nweather=0\n' "$1" > "$home/.config/ummitos/desktop.conf"
	local opener=
	[[ $2 != none ]] && opener="(sleep $2; mkdir -p \"\$HOME/.claude\"; exec \"\$HOME/open/claude\" 600) &"
	in_stack sh -c 'exec setsid "$@"' sh strace -f -qq -s 200 -e trace=execve -o "$log" \
		bwrap --dev-bind / / --unshare-pid --proc /proc --ro-bind /dev/null /usr/bin/claude \
		sh -c "$opener exec qs -c $CONFIG_ID" > "$STACK/watch.out" 2>&1 &
	sleep "$3"
	# Nothing below means anything unless the shell really started.
	grep -q 'Configuration Loaded' "$STACK/watch.out" && ok "the shell ran (card=$1)" || no "the shell ran (card=$1)" 'it never loaded'
}
ran() { grep -c -- "$1" "$log"; }
# Runs of the card's script, one per run: [the mode it was given].
script_runs() { grep -c "execve(\"[^\"]*claude-statusline.sh\", \[\"[^\"]*\"${1:+, \"$1\"}" "$log"; }
claude_runs() { grep 'execve("[^"]*/claude", ' "$log" | grep -v /open/claude | grep -c ' = 0'; }

watch 0 none 75
is 'card off: claude is never run' 0 "$(claude_runs)"
is 'card off: the card script is never run' 0 "$(script_runs)"
is 'card off: the usage file is never looked at' 0 "$(ran 'claude-usage.db')"

watch 1 none 60
is 'on, closed: claude is never run' 0 "$(claude_runs)"
is 'on, closed: no sign-in check' 0 "$(script_runs --auth)"
checks=$(script_runs --check)
((checks <= 2)) && ok 'on, closed: the install is looked for once, not again and again' || no 'on, closed: the install is looked for once, not again and again' "$checks times"
installs=$(script_runs --install)
((installs <= 2)) && ok 'on, closed: setting up is tried once' || no 'on, closed: setting up is tried once' "$installs times"

watch 1 25 75
is 'opened: one sign-in check' 1 "$(claude_runs)"
is 'opened: the status line is set up once its folder is there' command "$(jq -r '.statusLine.type // "none"' "$home/.claude/settings.json" 2> /dev/null)"
exit "$failed"
