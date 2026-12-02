#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2015 # Stubs and filters expand later; ok and no never fail, so A && ok || no is safe.
# check-claude.sh: what script/misc/claude-statusline.sh promises. Scratch state and config folders only;
# curl and wget are stubs that leave a mark, so any request fails the run.
# Usage: check-claude.sh   (exit 0 = holds)

repo=$(cd "$(dirname "$0")/../../../.." && pwd)
script=$repo/script/misc/claude-statusline.sh
work=$(mktemp -d) || exit 2
trap 'rm -rf "$work"' EXIT
failed=0
mkdir -p "$work/bin"
for tool in curl wget nc; do
	printf '#!/bin/sh\necho %s >> "%s/network"\n' "$tool" "$work" > "$work/bin/$tool"
done
chmod +x "$work/bin/"*
export PATH="$work/bin:$PATH"

ok() { echo "ok   $1"; }
no() { echo "FAIL $1; got: ${2:-nothing}"; failed=1; }
is() { # <name> <want> <got>
	if [[ $2 == "$3" ]]; then ok "$1"; else no "$1" "$3"; fi
}

fresh() {
	rm -rf "$work/state" "$work/claude"
	mkdir -p "$work/claude"
	export XDG_STATE_HOME=$work/state CLAUDE_CONFIG_DIR=$work/claude
	db=$work/state/ummitos/claude-usage.db
}
q() { sqlite3 "$db" "$1" 2> /dev/null; }
rows() { q "select count(*) from reading" || true; }
latest() { q "select cast(pct as integer) from reading where win='$1' order by at desc, rowid desc limit 1"; }

soon=$(($(date +%s) + 3600))
later=$(($(date +%s) + 500000))
# <session> <five pct or -> <week pct or ->
payload() {
	jq -cn --arg s "$1" --arg f "$2" --arg w "$3" --argjson fr "$soon" --argjson wr "$later" '
		{session_id: $s, cwd: "/secret/project", transcript_path: "/secret/t.jsonl", model: {display_name: "M"}}
		+ (if $f == "-" and $w == "-" then {} else {rate_limits: (
			(if $f == "-" then {} else {five_hour: {used_percentage: ($f | tonumber), resets_at: $fr}} end)
			+ (if $w == "-" then {} else {seven_day: {used_percentage: ($w | tonumber), resets_at: $wr}} end))} end)'
}
feed() { "$script" 2> "$work/err"; }

fresh
out=$(payload a - - | feed); is 'no rate_limits: exit 0' 0 $?
is 'no rate_limits: nothing stored' 0 "$(rows | grep . || echo 0)"
[[ -n $out ]] && ok 'no rate_limits: still prints a line' || no 'no rate_limits: still prints a line' "$out"

for bad in '' 'not json' '{"rate_limits":{"five_hour":{"used_percentage":"x","resets_at":1}}}' '{"rate_limits":{"five_hour":{"used_percentage":-4,"resets_at":99}}}' '{"rate_limits":null}' '[1,2]'; do
	fresh
	printf '%s' "$bad" | feed > /dev/null; rc=$?
	is "bad input '${bad:0:40}': exit 0, nothing stored" '0 0' "$rc $(rows | grep . || echo 0)"
done

fresh
out=$(payload a 23.5 41.2 | feed)
is 'both windows stored' 2 "$(rows)"
is 'five value' 23 "$(latest five)"
is 'week value' 41 "$(latest week)"
[[ $out == *23*% && $out == *41*% ]] && ok 'line shows both' || no 'line shows both' "$out"
is 'only numbers and the window are kept' 'at|win|pct|resets' "$(q "select group_concat(name,'|') from pragma_table_info('reading')")"
[[ -s $db ]] && ! grep -aq '/secret' "$db" && ok 'no path from the payload is in the file' || no 'no path from the payload is in the file' /secret
is 'database is private' 600 "$(stat -c %a "$db")"

fresh
payload a 10 - | feed > /dev/null
is 'five only' 'five' "$(q "select group_concat(win) from reading")"
fresh
payload a - 10 | feed > /dev/null
is 'week only' 'week' "$(q "select group_concat(win) from reading")"

fresh
payload a 20 30 | feed > /dev/null
payload a 20 30 | feed > /dev/null
is 'a repeat is not stored again' 2 "$(rows)"
payload b 25 30 | feed > /dev/null
payload a 20 30 | feed > /dev/null
is 'an idle session repeating old numbers does not win' 25 "$(latest five)"
payload a 31 30 | feed > /dev/null
is 'a new number from that session does' 31 "$(latest five)"

fresh
payload a 20 - | feed > /dev/null
q "insert into reading values ($(($(date +%s) - 9 * 86400)), 'five', 1, 1)"
payload a 21 - | feed > /dev/null
is 'readings older than a week are dropped' 0 "$(q "select count(*) from reading where at < $(($(date +%s) - 8 * 86400))")"

fresh
payload "x'; drop table reading; --" 5 - | feed > /dev/null
is 'a hostile session id harms nothing' 1 "$(rows)"

fresh
for i in $(seq 1 20); do payload "s$i" "$i" - | feed > /dev/null & done
wait
is '20 writers at once all land' 20 "$(rows)"

# Install and uninstall touch only our own statusLine.
cfg() { jq -c "$1" "$work/claude/settings.json" 2> /dev/null; }
fresh
echo '{"model":"m","hooks":{"x":1}}' > "$work/claude/settings.json"
chmod 640 "$work/claude/settings.json"
"$script" --install; is 'install: exit 0' 0 $?
is 'install: points at this script' "\"$(printf %q "$script")\"" "$(cfg .statusLine.command)"
is 'install: type' '"command"' "$(cfg .statusLine.type)"
is 'install: other keys kept' '{"model":"m","hooks":{"x":1}}' "$(cfg 'del(.statusLine)')"
is 'install: file mode kept' 640 "$(stat -c %a "$work/claude/settings.json")"
"$script" --install; is 'install twice: exit 0' 0 $?
"$script" --uninstall; is 'uninstall: exit 0' 0 $?
is 'uninstall: back to what it was' '{"model":"m","hooks":{"x":1}}' "$(cfg .)"

fresh
echo '{"statusLine":{"type":"command","command":"mine.sh"}}' > "$work/claude/settings.json"
"$script" --install; is 'install over another statusLine: exit 3' 3 $?
is 'install over another statusLine: untouched' '"mine.sh"' "$(cfg .statusLine.command)"
"$script" --uninstall; is 'uninstall leaves another statusLine' '"mine.sh"' "$(cfg .statusLine.command)"

fresh
"$script" --install; is 'no settings file yet: exit 0' 0 $?
is 'no settings file yet: created with the line' '"command"' "$(cfg .statusLine.type)"
fresh
rm -rf "$work/claude"
"$script" --install; is 'no Claude Code folder: exit 4' 4 $?
[[ ! -e $work/claude ]] && ok 'no Claude Code folder: none made' || no 'no Claude Code folder: none made' made
fresh
echo '{broken' > "$work/claude/settings.json"
"$script" --install; is 'unreadable settings: exit 5' 5 $?
is 'unreadable settings: untouched' '{broken' "$(cat "$work/claude/settings.json")"
fresh
echo '{}' > "$work/real.json"
ln -s "$work/real.json" "$work/claude/settings.json"
"$script" --install
[[ -L $work/claude/settings.json && $(jq -r .statusLine.type "$work/real.json") == command ]] && ok 'a linked settings file stays a link' || no 'a linked settings file stays a link' replaced

fresh
payload a 5 5 | feed > /dev/null
got=$("$repo/script/misc/wipe-traces.sh" --list claude | awk -F'\t' '$1 == "file" { print $3 }')
is 'the wipe page lists the database' "$db" "$got"

[[ ! -e $work/network ]] && ok 'no request was ever made' || no 'no request was ever made' "$(< "$work/network")"
! grep -qE '(curl|wget|api\.anthropic|credentials)' "$script" 2> /dev/null && [[ -e $script ]] && ok 'the script names no network tool or credential' || no 'the script names no network tool or credential' "$script"
exit "$failed"
