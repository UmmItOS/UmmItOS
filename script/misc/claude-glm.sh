#!/usr/bin/env bash

CLAUDE_PROVIDER=glm exec "$(dirname "$(readlink -f "$0")")/claude-ds.sh" "$@"
