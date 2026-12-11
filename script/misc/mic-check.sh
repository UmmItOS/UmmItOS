#!/usr/bin/env bash

source="${1:-$(pactl get-default-source)}"
mean=$(timeout 3 ffmpeg -hide_banner -f pulse -i "$source" -t 0.5 -af volumedetect -f null - 2>&1 | sed -n 's/.*mean_volume: \(-\?[0-9.]*\) dB/\1/p')
[[ -n "$mean" ]] && awk -v m="$mean" 'BEGIN { exit !(m <= -3) }'
