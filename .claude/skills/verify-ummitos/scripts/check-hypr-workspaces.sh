#!/usr/bin/env bash
# shellcheck disable=SC2015 # ok and no never fail, so A && ok || no is safe.
# check-hypr-workspaces.sh: the workspace rule in configs/hypr/hyprland/windowrules.lua, run in the verify stack.
# Off: no workspace keeps more than two tiled windows. On (perworkspace=1 in desktop.conf): one each. Both while the
# a quiet* window gives the focus back to the anchor the moment it opens, ahead of the rule under test, so the
# focused window is never the one that just opened: a move that acts on "the active window" moves the wrong one.
# Takes about 3 minutes.
# Usage: check-hypr-workspaces.sh   (exit 0 = holds)

V=$(cd "$(dirname "$0")" && pwd)
failed=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1; got: $2"; failed=1; }

"$V/up.sh" > /dev/null || exit 2
trap '"$V/down.sh" > /dev/null' EXIT
# shellcheck disable=SC1091
source "$V/env.sh"
conf=$(in_stack sh -c 'echo "$HOME"')/.config/ummitos/desktop.conf
mkdir -p "${conf%/*}"
sleep 15

# <count> <seconds each lives> <quiet 0|1>: opens windows at once; quiet ones hand the focus back to the anchor.
spawn() {
	local class=tile
	[[ $3 == 1 ]] && class=quiet
	in_stack sh -c "for i in \$(seq $1); do setsid kitty --class $class\$i --title $class\$i sleep $2 > /dev/null 2>&1 & done"
}
# Tiled windows per workspace, as "ws=count ...", and the total.
census() { in_stack hyprctl clients -j | jq -r '[.[] | select(.floating == false) | .workspace.name] | group_by(.) | map("\(.[0])=\(length)") | join(" ")'; }
most() { in_stack hyprctl clients -j | jq '[.[] | select(.floating == false) | .workspace.name] | group_by(.) | map(length) | max // 0'; }
total() { in_stack hyprctl clients -j | jq '[.[] | select(.floating == false)] | length'; }
settle() { sleep "$1"; }

{
	printf 'hl.on("window.open", function(w)\n    if w and w.class and w.class:match("^quiet") then\n'
	printf '        hl.dispatch(hl.dsp.focus({ window = "class:^anchor$" }))\n    end\nend)\n'
	cat "$STACK/hypr/hyprland/windowrules.lua"
} > "$STACK/windowrules.test" && mv "$STACK/windowrules.test" "$STACK/hypr/hyprland/windowrules.lua"
in_stack hyprctl reload > /dev/null
sleep 2
in_stack sh -c 'setsid kitty --class anchor --title anchor sleep 400 > /dev/null 2>&1 &'
sleep 3

printf 'perworkspace=0\n' > "$conf"
spawn 10 25 0; settle 10
t=$(total); m=$(most)
((t == 11)) && ok 'off: all ten windows opened' || no 'off: all ten windows opened' "$t tiled in total"
((m <= 2)) && ok 'off: no workspace holds more than two' || no 'off: no workspace holds more than two' "$(census)"
settle 22

spawn 10 25 1; settle 8
t=$(total); m=$(most)
((t == 11)) && ok 'off, focus handed back: all ten windows opened' || no 'off, focus handed back: all ten windows opened' "$t tiled in total"
((m <= 2)) && ok 'off, focus handed back: no workspace holds more than two' || no 'off, focus handed back: no workspace holds more than two' "$(census)"
settle 20

printf 'perworkspace=1\n' > "$conf"
spawn 6 25 0; settle 9
t=$(total); m=$(most)
((t == 7)) && ok 'on: all six windows opened' || no 'on: all six windows opened' "$t tiled in total"
((m <= 1)) && ok 'on: every window has a workspace of its own' || no 'on: every window has a workspace of its own' "$(census)"
settle 20

spawn 6 25 1; settle 8
t=$(total); m=$(most)
((t == 7)) && ok 'on, focus handed back: all six windows opened' || no 'on, focus handed back: all six windows opened' "$t tiled in total"
((m <= 1)) && ok 'on, focus handed back: every window has a workspace of its own' || no 'on, focus handed back: every window has a workspace of its own' "$(census)"

[[ $(in_stack hyprctl -j configerrors | jq -r '.[0] // ""') == "" ]] && ok 'no config errors' || no 'no config errors' "$(in_stack hyprctl -j configerrors)"
exit "$failed"
