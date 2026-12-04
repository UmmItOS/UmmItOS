#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2015 # Stub bodies expand later; ok and no never fail, so A && ok || no is safe.
# check-claude-ds.sh: what script/misc/claude-ds.sh does with its config file. claude is a stub that writes down
# what it was given. Usage: check-claude-ds.sh   (exit 0 = holds)

repo=$(cd "$(dirname "$0")/../../../.." && pwd)
script=$repo/script/misc/claude-ds.sh
work=$(mktemp -d) || exit 2
trap 'rm -rf "$work"' EXIT
failed=0
mkdir -p "$work/bin" "$work/ummitos"
printf '#!/bin/sh\nenv | grep -E "^(ANTHROPIC|CLAUDE_CODE|API|DISABLE)_" | sort > "%s/env"\nprintf "[%%s]" "$@" > "%s/args"\nexit 7\n' "$work" "$work" > "$work/bin/claude"
chmod +x "$work/bin/claude"
conf=$work/ummitos/claude-ds.conf
ok() { echo "ok   $1"; }
no() { echo "FAIL $1; got: ${2:-nothing}"; failed=1; }
is() { [[ $2 == "$3" ]] && ok "$1" || no "$1" "$3"; }
run() {
	rm -f "$work/env" "$work/args" "$work/pwned"
	env -i PATH="$work/bin:/usr/bin:/bin" HOME="$work" XDG_CONFIG_HOME="$work" "$script" "$@" > "$work/out" 2>&1
}
got() { grep -m1 "^$1=" "$work/env" 2> /dev/null | cut -d= -f2-; }
good='ANTHROPIC_BASE_URL=https://api.example.test/anthropic
ANTHROPIC_AUTH_TOKEN=tok-123'
write() { printf '%s\n' "$@" > "$conf"; }

rm -f "$conf"
run; is 'no config file: exit 1' 1 $?
[[ ! -e $work/env ]] && ok 'no config file: claude is not run' || no 'no config file: claude is not run' ran
grep -q claude-ds.conf "$work/out" && ok 'no config file: says which file' || no 'no config file: says which file' "$(< "$work/out")"

write "$good" 'ANTHROPIC_MODEL=big[1m]' 'ANTHROPIC_DEFAULT_OPUS_MODEL=big[1m]' 'ANTHROPIC_DEFAULT_SONNET_MODEL=big[1m]' \
	'ANTHROPIC_DEFAULT_HAIKU_MODEL=small' 'CLAUDE_CODE_SUBAGENT_MODEL=small' 'CLAUDE_CODE_EFFORT_LEVEL=max' 'CLAUDE_CODE_AUTO_COMPACT_WINDOW=786432'
run -p 'two words' ''; is "claude's own exit code comes back" 7 $?
is 'every setting reaches claude' 9 "$(grep -c . "$work/env")"
is 'a model with brackets is literal' 'big[1m]' "$(got ANTHROPIC_MODEL)"
is 'the token' tok-123 "$(got ANTHROPIC_AUTH_TOKEN)"
is 'arguments pass through untouched' '[-p][two words][]' "$(< "$work/args")"
! grep -q tok-123 "$work/out" && ok 'the token is not printed' || no 'the token is not printed' printed

write '# a comment' '' "$good" 'ANTHROPIC_MODEL="quoted model"' 'LD_PRELOAD=/tmp/x.so' 'PATH=/nowhere' 'not a setting'
run; is 'comments, blanks and junk are fine' 7 $?
is 'one pair of quotes is taken off' 'quoted model' "$(got ANTHROPIC_MODEL)"
[[ -z $(got LD_PRELOAD) ]] && ok 'other names are not exported' || no 'other names are not exported' LD_PRELOAD

write "$good" "ANTHROPIC_MODEL=\$(touch $work/pwned)" "CLAUDE_CODE_EFFORT_LEVEL=\`touch $work/pwned\`; touch $work/pwned"
run
[[ ! -e $work/pwned ]] && ok 'a value is never run' || no 'a value is never run' ran

printf '%s' "$good" > "$conf"
run; is 'no newline at the end: still read' tok-123 "$(got ANTHROPIC_AUTH_TOKEN)"
printf 'ANTHROPIC_BASE_URL=https://api.example.test\r\nANTHROPIC_AUTH_TOKEN=tok-123\r\n' > "$conf"
run; is 'Windows line ends are dropped' tok-123 "$(got ANTHROPIC_AUTH_TOKEN)"

for bad in 'ANTHROPIC_BASE_URL=https://api.example.test' 'ANTHROPIC_AUTH_TOKEN=tok-123' \
	$'ANTHROPIC_BASE_URL=http://api.example.test\nANTHROPIC_AUTH_TOKEN=tok-123' $'ANTHROPIC_BASE_URL=https://\nANTHROPIC_AUTH_TOKEN=tok-123'; do
	write "$bad"
	run; is "refused (${bad//$'\n'/, }): exit 1" 1 $?
	[[ ! -e $work/env ]] && ok '  and claude is not run' || no '  and claude is not run' ran
done
# claude-glm: the same script, its own file, so one provider's key never reaches the other.
glm=$repo/script/misc/claude-glm.sh
gconf=$work/ummitos/claude-glm.conf
runglm() {
	rm -f "$work/env" "$work/args"
	env -i PATH="$work/bin:/usr/bin:/bin" HOME="$work" XDG_CONFIG_HOME="$work" "$glm" "$@" > "$work/out" 2>&1
}
write "$good"
rm -f "$gconf"
runglm; is 'glm without its file: exit 1' 1 $?
[[ ! -e $work/env ]] && ok 'glm never uses the DeepSeek file' || no 'glm never uses the DeepSeek file' ran
grep -q claude-glm.conf "$work/out" && ok 'glm names its own file' || no 'glm names its own file' "$(< "$work/out")"
printf '%s\n' 'ANTHROPIC_BASE_URL=https://api.example.test/glm' 'ANTHROPIC_AUTH_TOKEN=glm-456' 'API_TIMEOUT_MS=3000000' \
	'CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1' 'CLAUDE_CODE_MAX_CONTEXT_TOKENS=1000000' 'DISABLE_TELEMETRY=1' 'CLAUDE_CODE_SIMPLE_SYSTEM_PROMPT=0' > "$gconf"
runglm 'x y'; is 'glm runs claude' 7 $?
is 'glm gets its own key' glm-456 "$(got ANTHROPIC_AUTH_TOKEN)"
is 'its extra settings reach claude' 7 "$(grep -c . "$work/env")"
is 'arguments pass through' '[x y]' "$(< "$work/args")"
run; is 'DeepSeek still gets its own key' tok-123 "$(got ANTHROPIC_AUTH_TOKEN)"
rm -f "$work/env"
env -i PATH="$work/bin:/usr/bin:/bin" HOME="$work" XDG_CONFIG_HOME="$work" CLAUDE_PROVIDER=../x "$script" > "$work/out" 2>&1
is 'an unknown provider: exit 1' 1 $?
[[ ! -e $work/env ]] && ok '  and claude is not run' || no '  and claude is not run' ran
# A real Anthropic key in the shell must not travel to the other service.
write "$good"
rm -f "$work/env"
env -i PATH="$work/bin:/usr/bin:/bin" HOME="$work" XDG_CONFIG_HOME="$work" ANTHROPIC_API_KEY=real-anthropic-key "$script" > "$work/out" 2>&1
[[ -z $(got ANTHROPIC_API_KEY) && $(got ANTHROPIC_AUTH_TOKEN) == tok-123 ]] && ok 'an exported ANTHROPIC_API_KEY is not passed on' || no 'an exported ANTHROPIC_API_KEY is not passed on' passed

# A new install has both commands.
for name in claude-ds claude-glm; do
	grep -qxF "$name() { ~/script/misc/$name.sh \"\$@\"; }" "$repo/configs/.zshrc" && ok "configs/.zshrc defines $name" || no "configs/.zshrc defines $name" missing
done
exit "$failed"
