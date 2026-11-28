#!/usr/bin/env bash
# Restart the UmmItOS shell: stop the running one, wait until it is gone, start one, wait until it answers.
# Usage: restart-shell.sh [config], default ummitos. Never start a second `qs -c ummitos` by hand: it takes the first one down.

cfg=${1:-ummitos}
log="$HOME/script/misc/restart-shell.log"
mkdir -p "${log%/*}"

say() {
	printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$log"
	echo "$*"
}

running() {
	qs list -c "$cfg" 2> /dev/null | grep -q '^Instance'
}

if [[ -z ${WAYLAND_DISPLAY:-} || -z ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
	say "Run this inside the Hyprland session: WAYLAND_DISPLAY or HYPRLAND_INSTANCE_SIGNATURE is not set."
	exit 2
fi

# A shell that dies while locked leaves an empty lock screen that only a TTY can recover.
if [[ $(qs -c "$cfg" ipc call lock isLocked 2> /dev/null) == true ]]; then
	say "The screen is locked; unlock first, then restart."
	exit 1
fi

if running; then
	qs kill -c "$cfg" > /dev/null 2>&1
	for ((i = 0; i < 50; i++)); do
		running || break
		sleep 0.1
	done
	if running; then
		say "The old shell did not stop within 5 s; nothing was started."
		exit 1
	fi
fi

qs -c "$cfg" -d > /dev/null 2>&1
for ((i = 0; i < 100; i++)); do
	if qs -c "$cfg" ipc show 2> /dev/null | grep -q '^target '; then
		say "Shell restarted ($cfg)."
		exit 0
	fi
	sleep 0.1
done
say "The shell did not answer within 10 s; read: qs log -c $cfg"
exit 1
