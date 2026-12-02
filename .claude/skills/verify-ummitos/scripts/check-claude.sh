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
# Only the tools the script needs, so a Claude Code installed on this machine is not seen.
mkdir -p "$work/tools"
for tool in env bash sh jq sqlite3 readlink cat cp mktemp chmod mv mkdir date rm sed seq stat awk grep ln find shred sync dirname basename sort wc tr cut timeout sleep unshare; do
	ln -s "$(command -v "$tool")" "$work/tools/$tool"
done
# A stand-in for an installed Claude Code; "gone" takes it away.
printf '#!/bin/sh\nexit 0\n' > "$work/claude-stub"
chmod +x "$work/claude-stub"
export PATH="$work/bin:$work/tools"

ok() { echo "ok   $1"; }
no() { echo "FAIL $1; got: ${2:-nothing}"; failed=1; }
is() { # <name> <want> <got>
	if [[ $2 == "$3" ]]; then ok "$1"; else no "$1" "$3"; fi
}

fresh() {
	rm -rf "${work:?}/state" "${work:?}/claude" "${work:?}/user"
	mkdir -p "$work/claude" "$work/user"
	export HOME=$work/user
	rm -f "$work/bin/claude"
	cp "$work/claude-stub" "$work/bin/claude"
	export XDG_STATE_HOME=$work/state CLAUDE_CONFIG_DIR=$work/claude
	db=$work/state/ummitos/claude-usage.db
}
gone() { rm -f "$work/bin/claude"; }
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

# Without Claude Code.
fresh; gone
"$script" --check; is 'no Claude Code anywhere: --check says no' 1 $?
"$script" --install; is 'no Claude Code: install exit 4' 4 $?
[[ ! -e $work/claude/settings.json ]] && ok 'no Claude Code: no settings file made' || no 'no Claude Code: no settings file made' made
echo '{"model":"m"}' > "$work/claude/settings.json"
"$script" --install; is 'no Claude Code, settings present: exit 4' 4 $?
is 'no Claude Code: settings untouched' '{"model":"m"}' "$(cfg .)"
[[ ! -e $db ]] && ok 'no Claude Code: no database made' || no 'no Claude Code: no database made' made
fresh; gone
mkdir -p "$work/user/.claude"
"$script" --check; is 'a lone .claude folder is not an install' 1 $?

fresh
chmod -x "$work/bin/claude"
"$script" --check; is 'a claude that cannot be run is not an install' 1 $?
fresh
"$script" --check; is '--check finds claude on PATH' 0 $?
fresh; gone
mkdir -p "$work/user/.local/bin"; cp "$work/claude-stub" "$work/user/.local/bin/claude"
"$script" --check; is '--check finds the native install off PATH' 0 $?
fresh; gone
echo '{}' > "$work/user/.claude.json"
"$script" --check; is 'a leftover .claude.json is not an install' 1 $?
# Running claude at all could go online, so detection only looks for the file.
fresh
printf '#!/bin/sh\necho ran >> "%s/ran"\n' "$work" > "$work/bin/claude"
"$script" --check; "$script" --install; "$script" --uninstall
[[ ! -e $work/ran ]] && ok 'claude is looked for, never run' || no 'claude is looked for, never run' ran

# Taken away after the card was on: switching off still cleans up.
fresh
"$script" --install
gone
"$script" --uninstall; is 'uninstall after Claude Code is gone: exit 0' 0 $?
is 'uninstall after Claude Code is gone: our line removed' null "$(cfg .statusLine)"

fresh
"$script" --uninstall; is 'uninstall with no settings file: exit 0' 0 $?
[[ ! -e $work/claude/settings.json ]] && ok 'uninstall with no settings file: none made' || no 'uninstall with no settings file: none made' made
fresh
rm -rf "$work/claude"
"$script" --uninstall; is 'uninstall with no Claude folder: exit 0' 0 $?

for other in '"mine"' 'false' '{"type":"command"}' '{"type":"command","command":"/x/claude-statusline.sh.bak"}'; do
	fresh
	echo "{\"statusLine\":$other}" > "$work/claude/settings.json"
	"$script" --install 2> /dev/null; is "statusLine $other: install exit 3" 3 $?
	"$script" --uninstall 2> /dev/null
	is "statusLine $other: left as it was" "$other" "$(cfg .statusLine)"
done
fresh
echo '{"statusLine":null}' > "$work/claude/settings.json"
"$script" --install; is 'a null statusLine is free to take' '"command"' "$(cfg .statusLine.type)"

# The installed command must run as Claude Code runs it, through a shell, from any folder.
fresh
mkdir -p "$work/with space"; cp "$script" "$work/with space/claude-statusline.sh"
"$work/with space/claude-statusline.sh" --install
out=$(payload a 7 8 | (cd / && sh -c "$(jq -r .statusLine.command "$work/claude/settings.json")"))
is 'a path with a space still runs' '5h 7% · 7d 8%' "$out"

# Other shapes of input.
fresh
out=$(echo '{"session_id":"a","model":{"display_name":"other"},"context_window":{"current_usage":{"input_tokens":9}}}' | feed)
is 'another provider: nothing stored' 0 "$(rows | grep . || echo 0)"
fresh
payload a 20 30 | feed > /dev/null
echo '{"session_id":"b","context_window":{"current_usage":{"input_tokens":9}}}' | feed > /dev/null
is 'another provider keeps the earlier numbers' 2 "$(rows)"
fresh
echo '{"rate_limits":{"spend_limit":{"used_percentage":5,"resets_at":9999999999}}}' | feed > /dev/null
is 'a gateway spend limit alone: nothing stored' 0 "$(rows | grep . || echo 0)"
fresh
echo "{\"rate_limits\":{\"five_hour\":5,\"seven_day\":{\"used_percentage\":9,\"resets_at\":$later}}}" | feed > /dev/null
is 'one broken window does not lose the other' 'week' "$(q "select group_concat(win) from reading")"
fresh
echo "{\"rate_limits\":{\"five_hour\":{\"used_percentage\":250,\"resets_at\":$soon}}}" | feed > /dev/null
is 'over 100 is stored as 100' 100 "$(latest five)"
is 'no session id: still stored' 1 "$(rows)"

# --auth: the one mode that runs claude. One word out, nothing else of the account.
# <exit> <json>
signed() {
	fresh
	printf '#!/bin/sh\necho "$* $CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC" >> "%s/calls"\ncat "%s/reply"\nexit %s\n' "$work" "$work" "$1" > "$work/bin/claude"
	printf '%s' "$2" > "$work/reply"
	rm -f "$work/calls"
}
auth() { "$script" --auth 2> /dev/null < /dev/null; }
plan='{"loggedIn":true,"authMethod":"claude.ai","apiProvider":"firstParty","email":"PRIVATE-MARK","orgName":"PRIVATE-MARK"}'
signed 0 "$plan"
is '--auth: a claude.ai login' ok "$(auth)"
is '--auth: asks only for the status, with extra traffic off' 'auth status --json 1' "$(cat "$work/calls")"
# A token or API key login tries to connect even with extra traffic off, so claude gets no network at all.
printf '#!/bin/sh\ngrep -c : /proc/net/dev >> "%s/links"\ncat "%s/reply"\n' "$work" "$work" > "$work/bin/claude"
auth > /dev/null
is '--auth: claude sees no network but its own loopback' 1 "$(cat "$work/links" 2> /dev/null)"
[[ ! -e $db ]] && ok '--auth: stores nothing' || no '--auth: stores nothing' made
signed 1 '{"loggedIn":false,"authMethod":"none","apiProvider":"firstParty"}'
is '--auth: not logged in' out "$(auth)"
for method in api_key third_party; do
	signed 0 "{\"loggedIn\":true,\"authMethod\":\"$method\",\"apiProvider\":\"firstParty\"}"
	is "--auth: $method has no plan limits" other "$(auth)"
done
token='{"loggedIn":true,"authMethod":"oauth_token","apiProvider":"firstParty"}'
signed 0 "$token"
is '--auth: a token alone could be either' unknown "$(auth)"
signed 0 "$token"
echo '{"env":{"ANTHROPIC_BASE_URL":"https://api.deepseek.example/anthropic"}}' > "$work/claude/settings.json"
is '--auth: another service set in settings' other "$(auth)"
signed 1 '{"loggedIn":false}'
echo '{"env":{"ANTHROPIC_BASE_URL":"https://api.deepseek.example/anthropic"}}' > "$work/claude/settings.json"
is '--auth: another service, no login' other "$(auth)"
signed 0 "$plan"
echo '{"env":{"ANTHROPIC_BASE_URL":"https://api.anthropic.com"}}' > "$work/claude/settings.json"
is '--auth: Anthropic'\''s own address is not another service' ok "$(auth)"
signed 0 "$plan"
is '--auth: another service from the environment' other "$(ANTHROPIC_BASE_URL=https://api.anthropic.com.example "$script" --auth < /dev/null)"
for reply in '' 'not json' '[]' '{"loggedIn":"yes"}'; do
	signed 0 "$reply"
	is "--auth: reply '$reply'" unknown "$(auth)"
done
fresh; gone
is '--auth without Claude Code' unknown "$(auth)"
fresh
printf '#!/bin/sh\nsleep 40\n' > "$work/bin/claude"
began=$SECONDS
is '--auth: a claude that hangs' unknown "$(auth)"
((SECONDS - began < 30)) && ok '--auth: and does not wait for it' || no '--auth: and does not wait for it' "$((SECONDS - began))s"

[[ ! -e $work/network ]] && ok 'no request was ever made' || no 'no request was ever made' "$(< "$work/network")"
! grep -qE '(curl|wget|api\.anthropic|credentials)' "$script" 2> /dev/null && [[ -e $script ]] && ok 'the script names no network tool or credential' || no 'the script names no network tool or credential' "$script"
exit "$failed"
