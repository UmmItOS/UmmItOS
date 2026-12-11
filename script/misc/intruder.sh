#!/usr/bin/env bash

dir=${XDG_STATE_HOME:-$HOME/.local/state}/ummitos/intruders

[[ $1 == --preview ]] && dir=${XDG_RUNTIME_DIR:?not in a session}/ummitos-intruder-preview

mkdir -p "$dir" && chmod 700 "$dir" && echo "$dir/$(date +%Y-%m-%d_%H-%M-%S).mp4"
