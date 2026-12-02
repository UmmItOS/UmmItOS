#!/usr/bin/env bash
# Claude Code's status line: keeps the 5-hour and weekly usage it hands over, for the desktop card.
# It makes no request of its own. Claude Code has the numbers only after a successful reply.
# Usage: claude-statusline.sh                          (the status line, JSON on stdin)
#        claude-statusline.sh --install | --uninstall  (our statusLine in Claude Code's settings)
#        claude-statusline.sh --check                  (exit 0 when Claude Code is here)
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

settings() { # <install|uninstall>
	local file=$dir/settings.json self command current new tmp
	if [[ $1 == install ]]; then
		installed || return 4
		# A new install has neither folder yet: one for its settings, one the shell watches.
		(umask 077 && mkdir -p "$dir" "$state") || return 1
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
	--install | --uninstall)
		settings "${1#--}"
		exit
		;;
esac

input=$(cat)

# The reply's token counts: they tell a new reply from a redraw of the last one.
size=$(jq -r '[.context_window.current_usage | objects | .[] | numbers] | add // 0 | floor' 2> /dev/null <<< "$input")
[[ $size =~ ^[0-9]+$ ]] || size=0

# One line per window that is there: window, percent, reset time, session. Anything odd is left out.
readings=$(jq -r '
	((.session_id // "") | if type == "string" and test("^[A-Za-z0-9-]{1,64}$") then . else "-" end) as $s
	| (.rate_limits // {}) as $l
	| (["five", $l.five_hour], ["week", $l.seven_day])
	| select((.[1] | type) == "object")
	| select((.[1].used_percentage | type) == "number" and (.[1].resets_at | type) == "number")
	| select(.[1].used_percentage >= 0 and .[1].resets_at > 0)
	| "\(.[0]) \([.[1].used_percentage, 100] | min) \(.[1].resets_at | floor) \($s)"
' 2> /dev/null <<< "$input")

# A reply with token counts but no limits at all: this login has none. Its size tells replies apart.
spent=$(jq -r '
	((.session_id // "") | if type == "string" and test("^[A-Za-z0-9-]{1,64}$") then . else "-" end) as $s
	| select(((.rate_limits // {}) | .five_hour == null and .seven_day == null and .spend_limit == null))
	| ([.context_window.current_usage | objects | .[] | numbers] | add // 0 | floor)
	| select(. > 0)
	| "\(.) \($s)"
' 2> /dev/null <<< "$input")

line=
sql=
by=
now=$(date +%s)
while read -r win pct resets session; do
	[[ -n $win ]] || continue
	label=5h
	[[ $win == week ]] && label=7d
	line+="${line:+ · }$label ${pct%.*}%"
	# Only a new reply or new numbers, so an idle window cannot bring old ones back.
	said="select 1 from seen where session = '$session' and win = '$win' and pct = $pct and resets = $resets"
	new="not exists ($said)"
	((size > 0)) && new+=" or not exists (select 1 from seen where session = '$session' and win = 'reply' and pct = $size)"
	sql+="insert into reading select $now, '$win', $pct, $resets where $new;
insert or replace into seen select '$session', '$win', $pct, $resets, $now where $new;
"
	by=$session
done <<< "$readings"
# After the windows, which compare with the reply before this one.
[[ -n $by ]] && ((size > 0)) && sql+="insert or replace into seen select '$by', 'reply', $size, 0, $now where not exists (select 1 from seen where session = '$by' and win = 'reply' and pct = $size);
"

if [[ -n $spent ]]; then
	read -r size session <<< "$spent"
	# A session that had limits and now shows none only saw its windows run out.
	new="not exists (select 1 from seen where session = '$session' and (win != 'none' or pct = $size))"
	sql+="insert into reading select $now, 'none', $size, 0 where $new;
insert or replace into seen select '$session', 'none', $size, 0, $now where $new;
"
fi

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
