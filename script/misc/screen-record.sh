#!/usr/bin/env bash

folder="$HOME/Videos/Recordings"
quality=ultra
fps=0
codec=hevc
cursor=1
conf="${XDG_CONFIG_HOME:-$HOME/.config}/ummitos/recording.conf"
if [[ -f "$conf" ]]; then
    while IFS='=' read -r key value; do
        case "$key" in
            folder | quality | fps | codec | cursor) [[ -n "$value" ]] && printf -v "$key" '%s' "$value" ;;
        esac
    done < "$conf"
fi
[[ "$codec" == avc ]] && codec=h264
dir="$folder"
log="$HOME/script/misc/screen-record.log"
state="${XDG_RUNTIME_DIR:?not in a session}/screen-record"

pid=$(cat "$state/pid" 2>/dev/null)
if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
    [[ "$1" == start ]] && exit 0
    asked=${EPOCHREALTIME/./}
    kill -INT "$pid"
    while kill -0 "$pid" 2>/dev/null; do sleep 0.1; done
    file=$(cat "$state/path" 2>/dev/null)
    [[ -e "$file" ]] || exit 0
    note=$(cat "$state/note" 2>/dev/null)
    rm -f "$state/path" "$state/note" "$state/pid"
    qs -c ummitos ipc call record stopped
    notify-send -a "Screen recording" "Recording saved" "$file${note:+
$note}"
    echo "$(date '+%F %T') saved $file (stop took $(( (${EPOCHREALTIME/./} - asked) / 1000 )) ms)" >> "$log"
    exit 0
fi

if [[ "$1" != start ]]; then
    qs -c ummitos ipc call record idle
    exec qs -c ummitos ipc call record open
fi

system=$2
mic=$3
mkdir -p "$dir" "$state"
rm -f "$state/note"
file="$dir/Recording_$(date +%Y-%m-%d_%H-%M-%S).mp4"
read -r output rate < <(hyprctl -j monitors | jq -r '.[] | select(.focused) | "\(.name) \(.refreshRate | round)"')
echo "$file" > "$state/path"

if [[ "$mic" == 1 ]] && ! "$HOME/script/misc/mic-check.sh"; then
    mic=0
    if [[ "$system" == 1 ]]; then
        echo "The microphone is not working, so only system sound was recorded. Reboot to fix it." > "$state/note"
    else
        echo "The microphone is not working, so the video is silent. Reboot to fix it." > "$state/note"
    fi
fi

audio=()
if [[ "$system" == 1 && "$mic" == 1 ]]; then
    audio=(-a "default_output|default_input")
elif [[ "$system" == 1 ]]; then
    audio=(-a default_output)
elif [[ "$mic" == 1 ]]; then
    audio=(-a default_input)
fi

[[ "$fps" == 0 ]] && fps=$rate
[[ "$cursor" == 0 ]] && cursor=no || cursor=yes

gpu-screen-recorder -w portal -restore-portal-session yes -f "$fps" -k "$codec" -q "$quality" -cr full -cursor "$cursor" "${audio[@]}" -o "$file" > /dev/null 2>> "$log" &
pid=$!
echo "$pid" > "$state/pid"
while kill -0 "$pid" 2> /dev/null && [[ ! -e $file ]]; do sleep 0.1; done
if [[ -e $file ]]; then
    echo "$(date '+%F %T') started $file on $output (system=$system mic=$mic)" >> "$log"
    qs -c ummitos ipc call record started
fi
wait "$pid"
rc=$?
if [[ ! -e $file ]]; then
    rm -f "$state/path" "$state/note" "$state/pid"
    qs -c ummitos ipc call record stopped
    notify-send -a "Screen recording" "Recording did not start" "Nothing was shared, or the recorder failed. See $log"
elif ((rc != 0)); then
    rm -f "$state/path" "$state/note" "$state/pid"
    qs -c ummitos ipc call record stopped
    notify-send -a "Screen recording" "Recording failed" "See $log"
fi
