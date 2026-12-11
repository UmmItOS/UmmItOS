#!/usr/bin/env bash

log="$HOME/script/misc/launch.log"

sh -c "$1" 2>&1 >/dev/null | while IFS= read -r line; do
    if [[ $line =~ :\ ([^:\ ]+):\ command\ not\ found$ || $line =~ ^[^:]+:\ [0-9]+:\ ([^:\ ]+):\ not\ found$ || $line =~ command\ not\ found:\ ([^:\ ]+)$ ]]; then
        missing=${BASH_REMATCH[1]}
    else
        continue
    fi

    echo "<ERROR> $(date +"%Y-%m-%d %H:%M:%S"): $missing not found, running: $1" >> "$log"
    (
        action=$(notify-send -a UmmItOS -u critical -A packages="Open Packages" \
            "$missing is not installed" \
            "The shortcut needs it. Install the package that provides $missing, or see what UmmItOS is missing in Settings → Packages.")
        [[ "$action" == packages ]] && qs -c ummitos ipc call settings page 1
    ) &
done
