#!/usr/bin/env bash
# Updates scratch installs from release to release with script/misc/release.sh: real git, stubs for qs, paru, pacman and hyprctl.
set -u
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

ok() { echo "ok   $*"; }
fail() { echo "FAIL $*"; }
check() { if [[ $2 == "$3" ]]; then ok "$1"; else fail "$1: got '$2', want '$3'"; fi; }
c() { git -c user.email=t@example.com -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"; }

mkdir "$tmp/bin" "$tmp/origin"
cat > "$tmp/bin/qs" <<'S'
#!/bin/bash
case $* in
	*isLocked*) [[ -e $HOME/locked ]] && echo true ;;
	list*) [[ -e $HOME/running ]] && echo "Instance 1" ;;
	kill*) rm -f "$HOME/running" ;;
	*-d) echo start >> "$HOME/starts"; grep -q broken "$HOME/.config/quickshell/ummitos/shell.qml" || touch "$HOME/running" ;;
	*'ipc show') [[ -e $HOME/running ]] && echo "target lock" ;;
esac
S
printf '#!/bin/bash\n[[ $1 == -T ]] && shift && for p; do [[ $p == have ]] || echo "$p"; done\n' > "$tmp/bin/pacman"
printf '#!/bin/bash\necho "$*" >> "$HOME/paru"\n' > "$tmp/bin/paru"
printf '#!/bin/bash\necho "$*" >> "$HOME/hyprctl"\n' > "$tmp/bin/hyprctl"
chmod +x "$tmp"/bin/*
export PATH=$tmp/bin:$PATH GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null UMMITOS_REPO=file://$tmp/origin
export WAYLAND_DISPLAY=stub HYPRLAND_INSTANCE_SIGNATURE=stub
unset UMMITOS_SHELL XDG_STATE_HOME XDG_CONFIG_HOME
[[ $(command -v qs) == "$tmp/bin/qs" ]] || { echo "the qs stub is not first in PATH; refusing to run" >&2; exit 2; }

release() { git add -A && c commit -qm "$1" && c tag "$1"; }
cd "$tmp/origin" || exit 2
git init -q -b master
git config uploadpack.allowFilter true
mkdir -p configs/quickshell/sounds configs/hypr/hyprland configs/kitty configs/nvim iso/wallpaper install script/misc
cp "$root"/script/misc/{release,doctor,restart-shell}.sh script/misc/
cp "$root/iso/copy-list" iso/
printf 'monitor = default\na\nb\nc\nd\nbinds = 1\n' > configs/hypr/hyprland.lua
echo 1 > configs/hypr/hyprland/shortcuts.lua
printf 'font = 1\n' > configs/kitty/kitty.conf
echo picture > iso/wallpaper/a.png
echo old > iso/wallpaper/removed-long-ago.png
printf 'extra/have\n' > install/packages_main
echo 0 > configs/quickshell/shell.qml
ln -s /dev/null configs/quickshell/sounds/silent
ln -s /nowhere/sound.oga configs/quickshell/sounds/missing
release v0.9.0
rm iso/wallpaper/removed-long-ago.png
echo 1 > configs/quickshell/shell.qml
echo 1 > configs/quickshell/Gone.qml
echo 1 > script/misc/tool.sh
release v1.9.0
echo 2 > configs/quickshell/shell.qml
rm configs/quickshell/Gone.qml
echo 2 > configs/quickshell/New.qml
echo 2 > script/misc/tool.sh
sed -i 's/binds = 1/binds = 2/' configs/hypr/hyprland.lua
echo 2 > configs/hypr/hyprland/shortcuts.lua
printf 'font = 2\n' > configs/kitty/kitty.conf
echo ours > configs/nvim/init.lua
echo picture > iso/wallpaper/香港.png
printf 'extra/have\nextra/new\n' > install/packages_main
release v1.10.0
echo unreleased > configs/quickshell/shell.qml
release v1.11.0-rc1
c tag nonsense

# a v1.9.0 install as the first boot makes it: a one-commit clone, and copies of its files
install_in() {
	export HOME=$tmp/$1
	repo=$HOME/UmmItOS
	mkdir -p "$HOME/.local/state/ummitos"
	git clone -q --branch v1.9.0 --depth 1 "file://$tmp/origin" "$repo" 2> /dev/null
	echo "$repo" > "$HOME/.local/state/ummitos/repo-path"
	cp "$root/script/misc/release.sh" "$HOME/release.sh"
	while IFS='|' read -r src dest; do
		[[ -e $repo/$src ]] || continue
		mkdir -p "$HOME/${dest%/*}" "$HOME/$dest"
		cp -R "$repo/$src/." "$HOME/$dest"
	done < "$repo/iso/copy-list"
	touch "$HOME/running"
	shell=$HOME/.config/quickshell/ummitos
}
update() { "$HOME/release.sh" update "$repo" > "$HOME/out" 2>&1; }
at() { git -C "$repo" describe --tags; }
starts() { wc -l 2> /dev/null < "$HOME/starts" || echo 0; }
# everything an update decides, in one line
desktop() {
	echo "$(at) $(cat "$shell/shell.qml") $(ls "$shell" | tr '\n' ' ')$(cat "$HOME/script/misc/tool.sh") $(tail -n 1 "$HOME/.config/hypr/hyprland.lua") $(cat "$HOME/.config/hypr/hyprland/shortcuts.lua" "$HOME/.config/kitty/kitty.conf" "$HOME/.config/nvim/init.lua" | tr '\n' ' ')$(ls "$HOME/.config/quickshell")"
}
new='v1.10.0 2 New.qml shell.qml sounds 2 binds = 2 2 font = 2 ours ummitos'

plain() {
	install_in plain
	check "a new install knows its release is not the newest" "$("$HOME/release.sh" status "$repo" --fetch | tr '\n' ' ')" 'latest v1.10.0 have  behind v1.10.0 '
	update
	check "a copied install lands on the newest release: shell, scripts and settings, not master or a candidate" "$? $(desktop)" "0 $new"
	check "only the releases it needs are downloaded" "$(git -C "$repo" tag | tr '\n' ' ')" 'v1.10.0 v1.9.0 '
	check "the packages the release added are offered, and only those missing" "$(cat "$HOME/paru")" '-S --needed new'
	check "Hyprland reads its new files" "$(cat "$HOME/hyprctl")" reload
	check "then nothing is behind" "$("$HOME/release.sh" status "$repo" --fetch | tr '\n' ' ')" 'latest v1.10.0 have v1.10.0 '
	rm "$HOME/.wallpaper/a.png"
	update
	check "a second run changes nothing, does not restart the shell, and leaves a file you deleted alone" "$? $(starts) $(ls "$HOME/.wallpaper") $(desktop)" "0 1 香港.png $new"
	check "links in the shell stay links, so a sound can point at /dev/null" "$(readlink "$shell/sounds/silent" "$shell/sounds/missing" | tr '\n' ' ')" '/dev/null /nowhere/sound.oga '
}

edited() {
	install_in edited
	sed -i 's/default/mine/' "$HOME/.config/hypr/hyprland.lua"
	echo 'font = mine' > "$HOME/.config/kitty/kitty.conf"
	mkdir -p "$HOME/.config/nvim"
	echo 'my own' > "$HOME/.config/nvim/my.lua"
	echo mine > "$shell/Gone.qml"
	echo mine > "$HOME/script/misc/tool.sh"
	update
	check "your monitor line stays and the release's change arrives" "$(sed -n '1p;$p' "$HOME/.config/hypr/hyprland.lua" | tr '\n' ' ')" 'monitor = mine binds = 2 '
	check "the merged file has a backup" "$(tail -n 1 "$HOME"/.config/hypr/hyprland.lua.bak.*)" 'binds = 1'
	check "a line both sides changed stays yours" "$(cat "$HOME/.config/kitty/kitty.conf")" 'font = mine'
	check "and is reported, with your own Neovim folder" "$(sed "s|$HOME/||g" "$HOME/.local/state/ummitos/kept" | tr '\n' ' ')" 'diff -r .config/kitty/kitty.conf UmmItOS/configs/kitty/kitty.conf diff -r .config/nvim UmmItOS/configs/nvim '
	check "your own Neovim folder gets nothing" "$(ls "$HOME/.config/nvim")" my.lua
	check "an edited script is replaced, and kept beside it" "$(cat "$HOME"/script/misc/tool.sh{,.bak.*} | tr '\n' ' ')" '2 mine '
	check "an edited shell is replaced, and kept beside it" "$(cat "$shell/shell.qml" "$HOME"/.config/quickshell/ummitos.bak.*/Gone.qml | tr '\n' ' ')" '2 mine '
}

broken() {
	install_in broken
	git clone -q "file://$tmp/origin" "$tmp/bad" 2> /dev/null
	(cd "$tmp/bad" && git checkout -q v1.10.0 && echo broken > configs/quickshell/shell.qml && release v1.10.1)
	UMMITOS_REPO=file://$tmp/bad
	bash -c 'setsid "$0" update "$1" & until [[ -s $HOME/starts ]]; do sleep 0.1; done; kill -KILL -- -$!; wait' "$HOME/release.sh" "$repo" &> /dev/null
	update
	check "a release whose shell does not start is undone, and says so, even when the window was closed before" "$? $(cat "$shell/shell.qml") $(ls "$HOME/.config/quickshell") $(cat "$HOME/.config/kitty/kitty.conf") $([[ -e $HOME/running ]] && echo running) $(grep -c 'old one is back' "$HOME/out")" '1 1 ummitos font = 1 running 1'
	check "it still counts as behind" "$("$HOME/release.sh" status "$repo" | grep behind)" 'behind v1.10.1'
	(cd "$tmp/bad" && echo 3 > configs/quickshell/shell.qml && release v1.10.2)
	update
	check "the next release works" "$? $(cat "$shell/shell.qml") $(cat "$HOME/.config/kitty/kitty.conf")" '0 3 font = 2'
}

gone() {
	install_in gone
	rm -rf "$repo"
	update
	check "a deleted UmmItOS folder is downloaded again and the update still works" "$? $(desktop)" "0 $new"
}

branches() {
	local old
	old=$(git -C "$tmp/origin" rev-parse v1.9.0)
	install_in branches
	rm -rf "$repo"
	git clone -q --depth 1 "file://$tmp/origin" "$repo"
	touch "$repo/.git/index.lock" "$repo/.git/shallow.lock"
	update
	check "a one-commit clone newer than the release does not go back, and stale git locks do not stop it" "$? $(git -C "$repo" rev-parse HEAD) $(cat "$shell/shell.qml")" "0 $(git -C "$tmp/origin" rev-parse master) unreleased"
	check "the older settings it finds are known as ours, and updated" "$(cat "$HOME/.config/kitty/kitty.conf") $(wc -l < "$HOME/.local/state/ummitos/kept")" 'font = 2 0'
	git -C "$repo" reset -q --hard "$old"
	update
	check "a clone on master moves to the release, not to master" "$? $(git -C "$repo" branch --show-current) $(desktop)" "0 master $new"
	git -C "$repo" reset -q --hard "$old"
	(cd "$repo" && c commit -q --allow-empty -m mine)
	before=$(git -C "$repo" rev-parse HEAD)
	update
	check "a clone with commits of its own is left alone, and says so" "$? $(git -C "$repo" rev-parse HEAD) $(grep -c 'cannot move to v1.10.0' "$HOME/out")" "1 $before 1"
}

links() {
	install_in links
	rm -rf "$shell"
	ln -s "$repo/configs/quickshell" "$shell"
	echo note >> "$repo/configs/hypr/hyprland/shortcuts.lua"
	echo edit > "$repo/iso/wallpaper/a.png"
	update
	check "a linked install stays linked, its scripts too, and the shell restarts" "$? $([[ -L $shell && -L $HOME/script/misc/tool.sh ]] && echo linked) $(cat "$shell/shell.qml") $(starts)" '0 linked 2 1'
	check "edits in the clone that do not fit go to git stash, with no conflict marks left" "$(git -C "$repo" stash list | wc -l) $(git -C "$repo" status --porcelain | wc -l) $(cat "$repo/configs/hypr/hyprland/shortcuts.lua")" '1 0 2'
}

offline() {
	install_in offline
	UMMITOS_REPO=file://$tmp/nowhere
	before=$(desktop 2> /dev/null)
	update
	check "offline says so and changes nothing" "$? $(grep -c 'Are you online' "$HOME/out") $(desktop 2> /dev/null)" "1 1 $before"
	"$HOME/release.sh" update "$HOME/script" 2> /dev/null
	check "a folder that is not a clone is refused" "$?" 2
}

locked() {
	install_in locked
	touch "$HOME/locked"
	update &
	sleep 1.5
	check "nothing changes behind the lock screen" "$(at) $(cat "$shell/shell.qml") $(starts)" 'v1.9.0 1 0'
	rm "$HOME/locked"
	wait
	check "it goes on once unlocked" "$(desktop)" "$new"
}

twice() {
	install_in twice
	flock "$HOME/.local/state/ummitos/update.lock" sleep 3 &
	sleep 0.3
	update
	check "a second update at the same time is refused" "$? $(grep -c 'Another window' "$HOME/out") $(cat "$shell/shell.qml")" '75 1 1'
}

unwritable() {
	install_in unwritable
	chmod 555 "$HOME/.config/kitty" "$HOME/.wallpaper"
	update
	check "a file that cannot be written fails the update, which stays behind" "$? $(cat "$HOME/.config/kitty/kitty.conf") $("$HOME/release.sh" status "$repo" | grep behind)" '1 font = 1 behind v1.10.0'
	chmod 755 "$HOME/.config/kitty" "$HOME/.wallpaper"
	update
	check "and the next run finishes it, new files too" "$? $(ls "$HOME/.wallpaper" | tr '\n' ' ') $(desktop)" "0 a.png 香港.png  $new"
}

# killed after $1 hundredths of a second, then run again
killed() {
	local got
	install_in "killed$1"
	sed -i 's/default/mine/' "$HOME/.config/hypr/hyprland.lua"
	echo mine > "$shell/Gone.qml"
	bash -c 'setsid "$0" update "$1" & sleep "0.$2"; kill -KILL -- -$!; wait' "$HOME/release.sh" "$repo" "$1" &> /dev/null
	update
	got="$? $(desktop | sed 's/ ummitos.bak.*//') $(head -n 1 "$HOME/.config/hypr/hyprland.lua") $(cat "$HOME"/.config/quickshell/ummitos.bak.*/Gone.qml)"
	[[ $got == "0 $new"*' monitor = mine mine' ]] || { fail "killed after 0.$1 s, then run again: got '$got'"; touch "$tmp/cut"; }
}

power_cuts() {
	local n
	for n in {02..80..3}; do killed "$n" & done
	wait
	[[ -e $tmp/cut ]] || ok "killed at 27 moments and run again, it ends in the same place"
}

for one in plain edited broken gone branches links offline locked twice unwritable; do (cd "$tmp" && "$one") > "$tmp/$one.txt" 2>&1 & done
wait
(cd "$tmp" && power_cuts) > "$tmp/power_cuts.txt" 2>&1
cat "$tmp"/{plain,edited,broken,gone,branches,links,offline,locked,twice,unwritable,power_cuts}.txt
! grep -qv '^ok ' "$tmp"/*.txt
