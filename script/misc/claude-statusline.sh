#!/usr/bin/env bash
# Claude Code's status line: keeps the 5-hour and weekly usage it hands over, for the desktop card.
# It makes no request of its own. Claude Code has the numbers only after a successful reply.
# --auth is the one mode that runs claude, and it does so with no network.
# Usage: claude-statusline.sh                          (the status line, JSON on stdin)
#        claude-statusline.sh --install | --uninstall  (our statusLine in Claude Code's settings)
#        claude-statusline.sh --check                  (exit 0 when Claude Code is here)
#        claude-statusline.sh --auth                   (ok, out, other or unknown)
# Exit of --install: 3 another statusLine is set, 4 no Claude Code, 5 unreadable settings.
# Style: https://style.ysap.sh/

dir=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
state=${XDG_STATE_HOME:-$HOME/.local/state}/ummitos
db=$state/claude-usage.db
# Seconds a reading is kept: the longer window.
keep=604800

# Looked for, never run. The native folder too: the shell's PATH is not the terminal's.
installed() {
	[[ -x $(command -v claude) || -x $HOME/.local/bin/claude ]]
}

# One word about the login: out, other (no claude.ai limits), ok, or unknown. Nothing else of the account leaves.
auth() {
	local bin base reply
	bin=$(command -v claude)
	[[ -x $bin ]] || bin=$HOME/.local/bin/claude
	[[ -x $bin ]] || { echo unknown; return; }
	base=${ANTHROPIC_BASE_URL:-$(jq -r '.env.ANTHROPIC_BASE_URL // empty' "$dir/settings.json" 2> /dev/null)}
	if [[ -n $base && ! $base =~ ^https://api\.anthropic\.com(/|$) ]]; then
		echo other
		return
	fi
	# No network namespace, no run: a token or API key login would go online otherwise.
	reply=$(cd "$HOME" && CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 timeout 15 unshare --map-current-user --net "$bin" auth status --json 2> /dev/null < /dev/null)
	jq -r 'if type != "object" then "unknown"
		elif .loggedIn == false then "out"
		elif .loggedIn != true then "unknown"
		elif .authMethod == "claude.ai" then "ok"
		elif .authMethod == "api_key" or .authMethod == "third_party" then "other"
		else "unknown" end' <<< "$reply" 2> /dev/null | grep . || echo unknown
}

settings() { # <install|uninstall>
	local file=$dir/settings.json self command current new tmp
	if [[ $1 == install ]]; then
		installed && [[ -d $dir ]] || return 4
	else
		[[ -f $file ]] || return 0
	fi
	self=$(readlink -f "${BASH_SOURCE[0]}")
	command=$(printf %q "$self")
	[[ -e $file ]] && file=$(readlink -f "$file")
	current=$(cat "$file" 2> /dev/null)
	current=${current:-'{}'}
	jq -e 'type == "object"' <<< "$current" > /dev/null 2>&1 || return 5
	# Ours is whatever runs a script of this name; anyone else's stays.
	if jq -e '.statusLine | . != null and ((type == "object" and (.command | type) == "string" and (.command | endswith("/claude-statusline.sh"))) | not)' <<< "$current" > /dev/null; then
		[[ $1 == install ]] && return 3
		return 0
	fi
	if [[ $1 == install ]]; then
		new=$(jq --arg c "$command" '.statusLine = {type: "command", command: $c}' <<< "$current") || return 5
	else
		new=$(jq 'del(.statusLine)' <<< "$current") || return 5
	fi
	tmp=$(mktemp "$file.XXXXXX") || return 1
	[[ -e $file ]] && chmod --reference="$file" "$tmp"
	printf '%s\n' "$new" > "$tmp" && mv "$tmp" "$file"
}

case $1 in
	--check)
		installed
		exit
		;;
	--auth)
		auth
		exit 0
		;;
	--install | --uninstall)
		settings "${1#--}"
		exit
		;;
esac

# One line per window that is there: window, percent, reset time, session. Anything odd is left out.
readings=$(jq -r '
	((.session_id // "") | if type == "string" and test("^[A-Za-z0-9-]{1,64}$") then . else "-" end) as $s
	| (.rate_limits // {}) as $l
	| (["five", $l.five_hour], ["week", $l.seven_day])
	| select((.[1] | type) == "object")
	| select((.[1].used_percentage | type) == "number" and (.[1].resets_at | type) == "number")
	| select(.[1].used_percentage >= 0 and .[1].resets_at > 0)
	| "\(.[0]) \([.[1].used_percentage, 100] | min) \(.[1].resets_at | floor) \($s)"
' 2> /dev/null)

line=
sql=
now=$(date +%s)
while read -r win pct resets session; do
	[[ -n $win ]] || continue
	label=5h
	[[ $win == week ]] && label=7d
	line+="${line:+ · }$label ${pct%.*}%"
	# Only what this session has not said before, so an idle window cannot bring old numbers back.
	said="select 1 from seen where session = '$session' and win = '$win' and pct = $pct and resets = $resets"
	sql+="insert into reading select $now, '$win', $pct, $resets where not exists ($said);
insert or replace into seen select '$session', '$win', $pct, $resets, $now where not exists ($said);
"
done <<< "$readings"

if [[ -n $sql ]]; then
	umask 077
	mkdir -p "$state"
	sqlite3 -bail -cmd '.timeout 5000' "$db" > /dev/null 2>&1 <<- SQL
		begin immediate;
		create table if not exists reading (at integer, win text, pct real, resets integer);
		create table if not exists seen (session text, win text, pct real, resets integer, at integer, primary key (session, win));
		$sql
		delete from reading where at < $now - $keep;
		delete from seen where at < $now - $keep;
		commit;
	SQL
fi

# A status line that prints nothing, or fails, leaves its row blank.
printf '%s\n' "${line:-usage shows after the first reply}"
exit 0
