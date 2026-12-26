#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2329

repo=$(cd "$(dirname "$0")/../../../.." && pwd)
work=$(mktemp -d) || exit 2
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/user/Downloads"
failed=0

verify() {
	local now before
	now=$("$3" "$4")
	before=$("$3" "$5")
	if [[ -z $now && -n $before ]]; then
		echo "ok   $1 $2; old code breaks on $before"
	else
		echo "FAIL $1 $2; now: ${now:-holds}; old code: ${before:-holds}"
		failed=1
	fi
}

old() {
	local path=$work/${1%^}-${2##*/}
	git -C "$repo" show "$1:$2" > "$path" || exit 2
	echo "$path"
}

printf '#!/bin/bash\nprintf "%%b" "$FFMPEG_SAYS"\n' > "$work/bin/ffmpeg"
printf '#!/bin/bash\necho default-mic\n' > "$work/bin/pactl"
chmod +x "$work/bin/"*

mic() {
	local says want got
	while IFS='|' read -r want says; do
		FFMPEG_SAYS=$says PATH="$work/bin:$PATH" bash "$1" some-mic > /dev/null 2>&1
		got=$(($? != 0))
		[[ $got == "$want" ]] || { echo "'$says'"; return; }
	done <<'CASES'
0|x mean_volume: -3 dB\n
0|x mean_volume: -3.1 dB\n
0|x mean_volume: -91.0 dB\nx max_volume: -80.0 dB\n
1|x mean_volume: -2.9 dB\n
1|x mean_volume: 0.0 dB\n
1|x mean_volume: -0.0 dB\n
1|
1|Connection refused\n
1|x max_volume: -20.0 dB\n
CASES
}
before_mic=$work/before-mic.sh
{
	git -C "$repo" show 5d547ed^:script/misc/screen-record.sh | sed -n '/^mic_dead() {/,/^}/p'
	echo '! mic_dead "$1"'
} > "$before_mic"
verify 5d547ed "a microphone passes only when it was read and is not stuck" mic "$repo/script/misc/mic-check.sh" "$before_mic"

siren() {
	local dir=$work/siren cmd pid before after
	rm -rf "$dir"
	mkdir -p "$dir"
	cmd=$(sed -n "/id: siren\$/,/command:/s/.*command: \[\"sh\", \"-c\", '\(.*\)', \"sh\".*/\1/p" "$1")
	printf '#!/bin/bash\n[[ $1 == get-volume ]] && echo "Volume: 0.90" || { echo x >> "$SIREN/unmutes"; echo $PPID > "$SIREN/loop"; }\n' > "$dir/wpctl"
	printf '#!/bin/bash\necho $$ > "$SIREN/player"\nexec sleep 8\n' > "$dir/pw-play"
	chmod +x "$dir/wpctl" "$dir/pw-play"
	SIREN=$dir PATH="$dir:$PATH" sh -c "$cmd" sh sound 0.6 &
	pid=$!
	sleep 1.5
	[[ -s $dir/unmutes && -s $dir/player ]] || echo "the siren never ran"
	kill "$pid"
	wait "$pid" 2> /dev/null
	sleep 1.5
	before=$(wc -l < "$dir/unmutes")
	sleep 2.5
	after=$(wc -l < "$dir/unmutes")
	((before == after)) || echo "the unmute loop outlives the siren"
	kill "$(cat "$dir/player")" 2> /dev/null && echo "the sound outlives the siren"
	[[ ! -s $dir/loop ]] || kill "$(cat "$dir/loop")" 2> /dev/null
	return 0
}
lock=configs/quickshell/lock/Lock.qml
verify v1.9.1 "stopping the siren stops its sound and its unmute loop" siren "$repo/$lock" "$(old v1.9.1 $lock)"

convert() { HOME="$work/user" bash "$1" "${@:2}" 2> /dev/null; }
state() { find "$work/pics" -type f -exec sha256sum {} + | sort; }

names() {
	local name fmt pics=$work/pics line out colour
	for name in 'plain' 'shot%d' 'shot%03d' '100%' '%%' '%o' 'a b' 'a[0]' 'a[1-2]' 'a*' 'a?' 'png:x' '-flag' '@list' '{a,b}' 'é中' 'a\b' "it's"; do
		for fmt in png gif jpg; do
			rm -rf "$pics"
			mkdir "$pics"
			magick -size 8x8 xc:red "PNG:$work/red.png"
			magick -size 8x8 xc:blue "PNG:$work/blue.png"
			cp "$work/red.png" "$pics/$name.png"
			for decoy in shot0 shot000 shot1 100 % a a0 ab x list b it; do
				[[ $decoy == "$name" ]] || cp "$work/blue.png" "$pics/$decoy.png"
				[[ $fmt == png ]] || cp "$work/blue.png" "$pics/$decoy.$fmt"
			done
			[[ -e $pics/$name.$fmt ]] || cp "$work/blue.png" "$pics/$name.$fmt"
			state > "$work/before"
			line=$(convert "$1" "$fmt" "$pics/$name.png")
			state > "$work/after"
			out=${line##*$'\t'}
			if [[ -n $(comm -23 "$work/before" "$work/after") ]]; then
				echo "$name.png to $fmt (changed a file)"
				return
			elif [[ $line != ok$'\t'* || ! -f $out || $(comm -13 "$work/before" "$work/after" | wc -l) != 1 ]]; then
				echo "$name.png to $fmt (no single new file: $line)"
				return
			fi
			cp "$out" "$work/out.$fmt"
			colour=$(magick "$work/out.$fmt" -resize '1x1!' -format '%[fx:r>0.5&&b<0.5]' info:)
			[[ $colour == 1 ]] || { echo "$name.png to $fmt (another picture)"; return; }
		done
	done
}
img=script/misc/img-convert.sh
verify 83ea9c7 "a conversion adds one picture of its own source and changes nothing else" names "$repo/$img" "$(old 83ea9c7^ $img)"

dangling() {
	rm -rf "$work/pics"
	mkdir "$work/pics"
	magick -size 8x8 xc:red "PNG:$work/pics/a.png"
	ln -s "$work/pics/elsewhere" "$work/pics/a.gif"
	convert "$1" gif "$work/pics/a.png" > /dev/null
	[[ ! -e $work/pics/elsewhere && -L $work/pics/a.gif && -f $work/pics/a-1.gif ]] || echo "a dangling a.gif"
}
verify 619b64f "a conversion never writes through a dangling link" dangling "$repo/$img" "$(old 619b64f^ $img)"

cat > "$work/bin/gpu-screen-recorder" <<'STUB'
#!/usr/bin/env python3
import os, signal, sys, time
signal.signal(signal.SIGINT, lambda *_: sys.exit(0))
out = sys.argv[sys.argv.index("-o") + 1]
for _ in range(100):
    if os.path.exists(os.environ["REC"] + "/picked"):
        open(out, "a").close()
    time.sleep(0.05)
STUB
printf '#!/bin/bash\necho "${@: -1}" >> "$REC/ipc"\n' > "$work/bin/qs"
printf '#!/bin/bash\necho "$3" >> "$REC/notices"\n' > "$work/bin/notify-send"
printf '#!/bin/bash\necho %s\n' "'[{\"focused\":true,\"name\":\"X\",\"refreshRate\":60}]'" > "$work/bin/hyprctl"
chmod +x "$work/bin/"*

recorder() {
	local rec=$work/rec pid first
	rm -rf "$rec"
	mkdir -p "$rec/run" "$rec/user/script/misc"
	: > "$rec/notices"
	[[ $2 == waiting ]] || touch "$rec/picked"
	run() { REC=$rec HOME=$rec/user XDG_CONFIG_HOME=$rec/user XDG_RUNTIME_DIR=$rec/run PATH="$work/bin:$PATH" timeout 8 bash "$@" > /dev/null 2>&1; }
	run "$1" start 0 0 &
	first=$!
	sleep 0.6
	pid=$(cat "$rec/run/screen-record/pid")
	run "$1" "${@:3}"
	sleep 0.4
	if kill -0 "$pid" 2> /dev/null; then echo -n alive; else echo -n stopped; fi
	echo " [$(paste -sd, "$rec/notices")] $(tail -n 1 "$rec/ipc" 2> /dev/null)"
	kill -INT "$pid" 2> /dev/null
	wait "$first"
}

recording() {
	local got
	got=$(recorder "$1" picked start 0 0)
	[[ $got == "alive [] started" ]] || { echo "start while recording: $got"; return; }
	got=$(recorder "$1" waiting start 0 0)
	[[ $got == "alive [] " ]] || { echo "start while picking: $got"; return; }
	got=$(recorder "$1" waiting)
	[[ $got == "stopped [Recording did not start] stopped" ]] || { echo "stop while picking: $got"; return; }
	got=$(recorder "$1" picked)
	[[ $got == "stopped [Recording saved] stopped" ]] || echo "stop while recording: $got"
}
rec=script/misc/screen-record.sh
verify c66324e "a second start never stops a recording, and only a real file is reported saved" recording "$repo/$rec" "$(old c66324e $rec)"

printf '#!/bin/bash\ncat >> "$REC/stored"\n' > "$work/bin/cliphist"
printf '#!/bin/bash\necho "$OFFERED"\n' > "$work/bin/wl-paste"
chmod +x "$work/bin/"*
clip() {
	local clip=$work/clip
	rm -rf "$clip"
	mkdir -p "$clip/ummitos"
	: > "$clip/stored"
	: > "$clip/ipc"
	cp "$1" "$clip/clip-store.sh"
	printf '#!/bin/bash\nexit 0\n' > "$clip/clipboard-expiry.sh"
	chmod +x "$clip/clipboard-expiry.sh"
	printf '%b' "$4" > "$clip/ummitos/privacy.conf"
	echo -n secret | REC=$clip OFFERED=$3 CLIPBOARD_STATE=$2 HOME=$clip XDG_CONFIG_HOME=$clip XDG_STATE_HOME=$clip PATH="$work/bin:$PATH" bash "$clip/clip-store.sh"
	echo "[$(cat "$clip/stored")] [$(paste -sd, "$clip/ipc")]"
}

secrets() {
	local state got
	for state in sensitive nil clear '' DATA 'data '; do
		got=$(clip "$1" "$state" text/plain '')
		[[ $got == "[] "* ]] || { echo "state '$state' stored something"; return; }
	done
	[[ $(clip "$1" data text/plain 'history=0\n') == "[] "* ]] || { echo "history off stored something"; return; }
	[[ $(clip "$1" data text/plain 'history=1\n') == "[secret] "* ]] || echo "an ordinary copy was not stored"
}
store=script/cliphist/clip-store.sh
verify 965a921 "only ordinary copies are stored, and none with history off" secrets "$repo/$store" "$(old 965a921^ $store)"

announced() {
	local state
	for state in sensitive nil clear ''; do
		[[ $(clip "$1" "$state" text/plain '') == *" []" ]] || { echo "state '$state' was announced"; return; }
	done
	[[ $(clip "$1" data text/plain '') == *" [text]" ]] || { echo "copied text was not announced"; return; }
	[[ $(clip "$1" data image/png '') == *" [image]" ]] || echo "a copied image was not announced"
}
verify 911ca2c "only ordinary copies are announced, once, as text or image" announced "$repo/$store" "$(old 911ca2c^ $store)"

copies() {
	local dir=$work/copy have dest name
	{
		echo 'prompt_yna() { return 0; }; pause_and_continue() { :; }'
		sed -n '/^copy_any() {/,/^}/p; /^safe_copy() {/,/^}/p' "$1"
	} > "$work/copy.sh"
	for name in app 'a b' .hidden; do
		for have in new existing; do
			rm -rf "$dir"
			mkdir -p "$dir/src/$name/sub"
			echo new > "$dir/src/$name/sub/.conf"
			echo new > "$dir/src/file"
			dest="$dir/out/deep/$name"
			[[ $have == new ]] || { mkdir -p "$dest"; echo old > "$dest/mine"; echo old > "$dir/out/deep/file"; }
			bash -c 'source "$1"; safe_copy "$2/src/$3" "$4" x 1 1; safe_copy "$2/src/file" "$2/out/deep/file" x 1 1' _ "$work/copy.sh" "$dir" "$name" "$dest" &> /dev/null
			if [[ $(cat "$dest/sub/.conf" 2> /dev/null) != new || -e $dest/$name || $(cat "$dir/out/deep/file" 2> /dev/null) != new ]]; then
				echo "$name to a(n) $have folder"
				return
			fi
			[[ $have == new || $(cat "$dest/mine") == old ]] || { echo "$name removed the user's own file"; return; }
		done
	done
}
copy=install/copy-config.sh
verify 338177b "a config copy lands exactly at its destination and keeps other files" copies "$repo/$copy" "$(old 338177b^ $copy)"

pull() {
	local home=$work/linked repo=$work/linked/repo out
	rm -rf "$home"
	mkdir -p "$repo/.git" "$repo/configs/quickshell" "$repo/script/misc" "$home/.config/quickshell" "$home/script/misc"
	ln -s "$repo/configs/quickshell" "$home/.config/quickshell/ummitos"
	echo one > "$repo/script/misc/tool.sh"
	echo zero > "$home/script/misc/tool.sh"
	echo mine > "$home/script/misc/mine.log"
	doctor() { HOME=$home XDG_CONFIG_HOME=$home/.config XDG_STATE_HOME=$home/state REC=$home PATH="$work/bin:$PATH" timeout 30 bash "$@" 2> /dev/null; }
	out=$(doctor "$1" | grep -P '\tScripts\tmisc/tool.sh\t')
	[[ $out == fail* ]] || { echo "an old copy is only '${out%%$'\t'*}'"; return; }
	doctor "$1" --fix scripts > /dev/null
	echo two > "$repo/script/misc/tool.new"
	mv "$repo/script/misc/tool.new" "$repo/script/misc/tool.sh"
	[[ $(cat "$home/script/misc/tool.sh") == two ]] || { echo "a pull left the old script"; return; }
	[[ $(cat "$home/script/misc/mine.log") == mine ]] || { echo "the user's own file changed"; return; }
	[[ $(doctor "$1" | grep -cP '^(warn|fail)\tScripts\t') == 0 ]] || { echo "still reported after the fix"; return; }
	rm "$home/.config/quickshell/ummitos" "$home/script/misc/tool.sh"
	mkdir -p "$home/.config/quickshell/ummitos" "$home/state/ummitos"
	echo "$repo" > "$home/state/ummitos/repo-path"
	doctor "$1" --fix scripts > /dev/null
	[[ -f $home/script/misc/tool.sh && ! -L $home/script/misc/tool.sh ]] || echo "an unlinked install got a link"
}
doctor=script/misc/doctor.sh
verify 3ec3829 "on a linked install an old script is a failure, and once fixed a pull updates it" pull "$repo/$doctor" "$(old 3ec3829 $doctor)"

capture() {
	local home=$work/capture live before mode
	live=$home/.config/hypr/hyprland/permissions.lua
	before=$work/permissions.before
	for mode in missing denied off; do
		rm -rf "$home"
		mkdir -p "$home/UmmItOS/.git" "${live%/*}"
		echo "hl.config({ ecosystem = { enforce_permissions = $([[ $mode == off ]] && echo false || echo true) } })" > "$live"
		[[ $mode != denied ]] || echo 'hl.permission({ binary = "/usr/bin/quickshell", type = "screencopy", mode = "deny" })' >> "$live"
		cp "$live" "$before"
		for _ in 1 2; do
			HOME=$home XDG_CONFIG_HOME=$home/.config XDG_STATE_HOME=$home/state REC=$home PATH="$work/bin:$PATH" timeout 30 bash "$1" &> /dev/null
		done
		if [[ $mode != missing ]]; then
			cmp -s "$before" "$live" || { echo "a file with the rule $mode was changed"; return; }
		elif [[ $(grep -c 'binary = "/usr/bin/quickshell", type = "screencopy", mode = "allow"' "$live") != 1 ]]; then
			echo "an older permissions.lua, where Hyprland asks at every login"
			return
		elif ! cmp -s "$before" "$live".bak.*; then
			echo "no backup of the user's file"
			return
		fi
	done
}
verify ff07ce2 "an older Hyprland config lets the shell capture the screen without asking" capture "$repo/$doctor" "$(old ff07ce2 $doctor)"

# The stubs are the whole PATH, so the real qs can never be reached.
mkdir -p "$work/lockbin" "$work/before-lock"
for tool in bash cat dirname grep; do ln -s "$(command -v $tool)" "$work/lockbin/$tool"; done
printf '#!/bin/bash\ncase ${*: -1} in\nlock) echo lock >> "$LOCK/locked" ;;\nisLocked) [[ -e $LOCK/locked ]] && echo true ;;\nesac\n' > "$work/lockbin/qs"
printf '#!/bin/bash\necho "$*" >> "$LOCK/notices"\n' > "$work/lockbin/notify-send"
printf '#!/bin/bash\nexit 0\n' | tee "$work/lockbin/sleep" > "$work/lockbin/qemu-system-x86_64"
printf '#!/bin/bash\nexit 1\n' > "$work/lockbin/pgrep"
chmod +x "$work/lockbin/"{qs,notify-send,sleep,qemu-system-x86_64,pgrep}
for name in lock.sh detect_vm.sh; do git -C "$repo" show "ec48dfd:script/hypr/lock/$name" > "$work/before-lock/$name" || exit 2; done

autolock() {
	local dir=$work/autolock script text
	run() { rm -f "$dir/locked" "$dir/notices"; LOCK=$dir HOME=$dir XDG_CONFIG_HOME='' PATH="$work/lockbin" bash "$1" &> /dev/null; }
	mkdir -p "$dir/.config/ummitos"
	for script in lock.sh detect_vm.sh; do
		printf 'mask=1\nautolock=0\nfps=0\n' > "$dir/.config/ummitos/desktop.conf"
		run "$1/$script" && [[ ! -e $dir/locked && ! -e $dir/notices ]] || { echo "$script with it off"; return; }
		rm "$dir/.config/ummitos/desktop.conf"
		run "$1/$script"
		[[ -e $dir/locked ]] || { echo "$script with no file"; return; }
		for text in '' 'autolock=1\n' 'autolock=\n' '#autolock=0\n' 'autolock=01\n'; do
			printf '%b' "$text" > "$dir/.config/ummitos/desktop.conf"
			run "$1/$script"
			[[ -e $dir/locked ]] || { echo "$script with '$text'"; return; }
		done
	done
}
verify ec48dfd "with automatic locking off nothing locks or warns, and otherwise it locks" autolock "$repo/script/hypr/lock" "$work/before-lock"

exit $failed
