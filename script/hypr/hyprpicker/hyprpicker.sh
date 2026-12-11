#!/usr/bin/env bash

notify() {
    local message="$1"
    local urgency="$2"

    notify-send -a "Color picker" -u "$urgency" "Color picker" "$message"

    local datetime
    datetime=$(date +"%Y-%m-%d %H:%M:%S")
    local noti="NOTICE"
    local message_show="It's Hyprpicker"

    echo "<$noti> $datetime: $message $message_show" >> ~/script/hypr/hyprpicker/hyprpicker.log
}


if ! command -v hyprpicker &> /dev/null; then
    notify "Hyprpicker is not installed." critical
    exit 1
fi

qs -c ummitos ipc call copied mute &> /dev/null
color=$(hyprpicker --autocopy)
(sleep 1; qs -c ummitos ipc call copied unmute &> /dev/null) &

if [[ -z "$color" ]]; then
    notify "No color selected." low
else
    color=${color/#\#/}

    notify "#$color copied to clipboard." normal

    echo "$color"
fi
