#!/usr/bin/env bash
# Claude Code on GLM (Z.ai): claude-ds.sh with its own file, claude-glm.conf.
# In ~/.zshrc: claude-glm() { ~/script/misc/claude-glm.sh "$@"; }
# Style: https://style.ysap.sh/

CLAUDE_PROVIDER=glm exec "$(dirname "$(readlink -f "$0")")/claude-ds.sh" "$@"
