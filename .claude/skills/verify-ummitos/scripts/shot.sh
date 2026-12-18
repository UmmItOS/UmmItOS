#!/usr/bin/env bash
source "$(dirname "$0")/env.sh"
out=$EVIDENCE/$(date +%H%M%S)-${1:-shot}.png
in_stack timeout 10 grim -o VERIFY "$out" && echo "$out"
