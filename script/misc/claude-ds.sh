#!/usr/bin/env bash
# Claude Code on another provider (DeepSeek), set up from one file that Settings → Agent writes.
# Usage: claude-ds.sh [claude's arguments]
# In ~/.zshrc: claude-ds() { ~/script/misc/claude-ds.sh "$@"; }
# Style: https://style.ysap.sh/

# ds (DeepSeek) or glm (claude-glm.sh): each has its own file, so a key only goes to its own service.
provider=${CLAUDE_PROVIDER:-ds}
[[ $provider == @(ds|glm) ]] || { echo "claude-ds: unknown provider" >&2; exit 1; }
unset CLAUDE_PROVIDER
conf=${XDG_CONFIG_HOME:-$HOME/.config}/ummitos/claude-$provider.conf

die() {
	echo "claude-$provider: $1 (Settings → Agent, or $conf)" >&2
	exit 1
}

[[ -r $conf ]] || die 'not set up yet'

# Read as data, never sourced: only these names, each value taken as it is written.
base=
token=
while IFS= read -r line || [[ -n $line ]]; do
	line=${line%$'\r'}
	name=${line%%=*}
	value=${line#*=}
	[[ $value == \"*\" ]] && value=${value:1:-1}
	[[ $line == *=* ]] || continue
	case $name in
		ANTHROPIC_BASE_URL) base=$value ;;
		ANTHROPIC_AUTH_TOKEN) token=$value ;;
		ANTHROPIC_MODEL | ANTHROPIC_DEFAULT_OPUS_MODEL | ANTHROPIC_DEFAULT_SONNET_MODEL | ANTHROPIC_DEFAULT_HAIKU_MODEL) ;;
		CLAUDE_CODE_SUBAGENT_MODEL | CLAUDE_CODE_EFFORT_LEVEL | CLAUDE_CODE_AUTO_COMPACT_WINDOW) ;;
		CLAUDE_CODE_MAX_CONTEXT_TOKENS | CLAUDE_CODE_SIMPLE_SYSTEM_PROMPT | CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC) ;;
		API_TIMEOUT_MS | DISABLE_TELEMETRY) ;;
		*) continue ;;
	esac
	[[ -n $value ]] && export "$name=$value"
done < "$conf"

# The token goes to this address, so nothing but https.
[[ $base == https://?* ]] || die 'the address must start with https://'
[[ -n $token ]] || die 'no key saved'

# A real Anthropic key from the shell would otherwise go to the other service.
unset ANTHROPIC_API_KEY
exec claude "$@"
