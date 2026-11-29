#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2329 # Stub bodies expand later, and verify calls the checks by name.
# check-scripts.sh: properties that past fixes of script/misc restored. Each must hold now and fail on the code
# just before its fix. Everything runs in a scratch folder: ffmpeg and pactl are stubs, magick is real.
# Usage: check-scripts.sh   (exit 0 = all hold now and all fail on the old code)

repo=$(cd "$(dirname "$0")/../../../.." && pwd)
work=$(mktemp -d) || exit 2
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/user/Downloads"
failed=0

# Each check prints the first input that breaks the property, or nothing. $1 is the script to test.
verify() { # <fix> <name> <check> <script now> <script before>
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

old() { # <revision> <file>: that version's path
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
# The check was a function inside the recording script then.
before_mic=$work/before-mic.sh
{
	git -C "$repo" show 5d547ed^:script/misc/screen-record.sh | sed -n '/^mic_dead() {/,/^}/p'
	echo '! mic_dead "$1"'
} > "$before_mic"
verify 5d547ed "a microphone passes only when it was read and is not stuck" mic "$repo/script/misc/mic-check.sh" "$before_mic"

convert() { HOME="$work/user" bash "$1" "${@:2}" 2> /dev/null; }
state() { find "$work/pics" -type f -exec sha256sum {} + | sort; }

# Converting any name adds one new picture, of that source, and leaves every other file alone.
names() {
	local name fmt pics=$work/pics line out colour
	for name in 'plain' 'shot%d' 'shot%03d' '100%' '%%' '%o' 'a b' 'a[0]' 'a[1-2]' 'a*' 'a?' 'png:x' '-flag' '@list' '{a,b}' 'é中' 'a\b' "it's"; do
		for fmt in png gif jpg; do
			rm -rf "$pics"
			mkdir "$pics"
			magick -size 8x8 xc:red "PNG:$work/red.png"
			magick -size 8x8 xc:blue "PNG:$work/blue.png"
			cp "$work/red.png" "$pics/$name.png"
			# Names the source's own could be expanded to, and the plain output name.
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

exit $failed
