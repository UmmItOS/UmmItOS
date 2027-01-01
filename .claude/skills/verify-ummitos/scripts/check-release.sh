#!/usr/bin/env bash
set -u
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

ok() { echo "ok   $*"; }
fail() { echo "FAIL $*"; }
check() {
	if [[ $2 == "$3" ]]; then ok "$1"; else fail "$1"$'\n'"$(diff <(echo "$3") <(echo "$2") | sed -n 's/^</     want:/p; s/^>/     got: /p')"; fi
}
lines() { printf '%s\n' "$@"; }
c() { git -c user.email=t@example.com -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"; }

mkdir "$tmp/bin" "$tmp/origin"
cat > "$tmp/bin/qs" <<'S'
#!/bin/bash
case $* in
	*isLocked*) [[ -e $HOME/locked ]] && echo true ;;
	list*) [[ -e $HOME/running ]] && printf 'Instance %s:\n  Process ID: %s\n' $(cat "$HOME/running") ;;
	kill*)
		read -r id pid < "$HOME/running"
		case $(cat "$HOME/crashes" 2> /dev/null) in
			'') rm -f "$HOME/running" ;;
			at-once) echo "again $pid" > "$HOME/running" ;;
			late) rm -f "$HOME/running"; (sleep 0.5; echo "again $pid" > "$HOME/running") &> /dev/null & ;;
		esac
		;;
	*-d) echo start >> "$HOME/starts"; grep -q broken "$HOME/.config/quickshell/ummitos/shell.qml" || echo "new 999999999" > "$HOME/running" ;;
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
old_versions=20
for ((n = 1; n <= old_versions; n++)); do
	echo "font = 0.$n" > configs/kitty/kitty.conf
	git add -A && c commit -qm "font $n"
done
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
echo unreleased > configs/hypr/hyprland/shortcuts.lua
release v1.11.0-rc1
c tag nonsense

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
	echo "old 999999999" > "$HOME/running"
	shell=$HOME/.config/quickshell/ummitos
}
update() { "$HOME/release.sh" update "$repo" > "$HOME/out" 2>&1; }
at() { git -C "$repo" describe --tags; }
starts() { wc -l 2> /dev/null < "$HOME/starts" || echo 0; }
desktop() {
	echo "release: $(at)"
	echo "shell.qml: $(cat "$shell/shell.qml")"
	echo "shell files: $(ls "$shell" | paste -sd ' ')"
	echo "tool.sh: $(cat "$HOME/script/misc/tool.sh")"
	echo "hyprland.lua ends: $(tail -n 1 "$HOME/.config/hypr/hyprland.lua")"
	echo "shortcuts.lua: $(cat "$HOME/.config/hypr/hyprland/shortcuts.lua")"
	echo "kitty.conf: $(cat "$HOME/.config/kitty/kitty.conf")"
	echo "nvim/init.lua: $(cat "$HOME/.config/nvim/init.lua")"
	echo "shell folders: $(ls "$HOME/.config/quickshell" | paste -sd ' ')"
}
new='release: v1.10.0
shell.qml: 2
shell files: New.qml shell.qml sounds
tool.sh: 2
hyprland.lua ends: binds = 2
shortcuts.lua: 2
kitty.conf: font = 2
nvim/init.lua: ours
shell folders: ummitos'
update_lands() {
	update
	check "$1" "$(lines "exit $?" "$(desktop)")" "$(lines 'exit 0' "$new")"
}
few_downloads() {
	local rc n
	GIT_TRACE=$HOME/trace update
	rc=$?
	# git writes this line once per connection, whichever command made it
	n=$(grep -c 'built-in: git upload-pack' "$HOME/trace")
	check "$1" "exit $rc, $( ((n > 0 && n < old_versions)) && echo few || echo "$n") downloads" 'exit 0, few downloads'
}

plain() {
	install_in plain
	check "a new install knows its release is not the newest" "$("$HOME/release.sh" status "$repo" --fetch | tr '\n' ' ')" 'latest v1.10.0 have  behind v1.10.0 '
	update_lands "a copied install lands on the newest release: shell, scripts and settings, not master or a candidate"
	check "only the releases it needs are downloaded" "$(git -C "$repo" tag | tr '\n' ' ')" 'v1.10.0 v1.9.0 '
	check "the packages the release added are offered, and only those missing" "$(cat "$HOME/paru")" '-S --needed new'
	check "Hyprland reads its new files" "$(cat "$HOME/hyprctl")" reload
	check "then nothing is behind" "$("$HOME/release.sh" status "$repo" --fetch | tr '\n' ' ')" 'latest v1.10.0 have v1.10.0 '
	rm "$HOME/.wallpaper/a.png"
	update_lands "a second run changes nothing"
	check "it does not restart the shell" "$(starts)" 1
	check "it leaves a file you deleted alone" "$(ls "$HOME/.wallpaper")" 香港.png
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
	few_downloads "a one-commit clone does not download the old versions of an edited file one by one"
	check "your monitor line stays and the release's change arrives" "$(sed -n '1p;$p' "$HOME/.config/hypr/hyprland.lua" | tr '\n' ' ')" 'monitor = mine binds = 2 '
	check "the merged file has a backup" "$(tail -n 1 "$HOME"/.config/hypr/hyprland.lua.bak.*)" 'binds = 1'
	check "a line both sides changed stays yours" "$(cat "$HOME/.config/kitty/kitty.conf")" 'font = mine'
	check "and is reported, with your own Neovim folder" "$(sed "s|$HOME/||g" "$HOME/.local/state/ummitos/kept" | tr '\n' ' ')" 'diff -r .config/kitty/kitty.conf UmmItOS/configs/kitty/kitty.conf diff -r .config/nvim UmmItOS/configs/nvim '
	check "your own Neovim folder gets nothing" "$(ls "$HOME/.config/nvim")" my.lua
	check "an edited script is replaced, and kept beside it" "$(cat "$HOME"/script/misc/tool.sh{,.bak.*} | tr '\n' ' ')" '2 mine '
	check "an edited shell is replaced, and kept beside it" "$(cat "$shell/shell.qml" "$HOME"/.config/quickshell/ummitos.bak.*/Gone.qml | tr '\n' ' ')" '2 mine '
}

close_window_during_restart() {
	rm -f "$HOME/starts"
	bash -c 'setsid "$0" update "$1" & for _ in {1..100}; do [[ -s $HOME/starts ]] && break; sleep 0.1; done; kill -KILL -- -$!; wait' "$HOME/release.sh" "$repo" &> /dev/null
}

broken() {
	install_in broken
	git clone -q "file://$tmp/origin" "$tmp/bad" 2> /dev/null
	(cd "$tmp/bad" && git checkout -q v1.10.0 && echo broken > configs/quickshell/shell.qml && release v1.10.1)
	UMMITOS_REPO=file://$tmp/bad
	close_window_during_restart
	update
	check "a release whose shell does not start is undone, and says so, even when the window was closed before" "$? $(cat "$shell/shell.qml") $(ls "$HOME/.config/quickshell") $(cat "$HOME/.config/kitty/kitty.conf") $([[ -e $HOME/running ]] && echo running) $(grep -c 'old one is back' "$HOME/out")" '1 1 ummitos font = 1 running 1'
	check "it still counts as behind" "$("$HOME/release.sh" status "$repo" | grep behind)" 'behind v1.10.1'
	close_window_during_restart
	(cd "$tmp/bad" && echo 3 > configs/quickshell/shell.qml && release v1.10.2)
	update
	check "the next release works, even when the window was closed on the broken one" "$? $(cat "$shell/shell.qml") $(cat "$HOME/.config/kitty/kitty.conf")" '0 3 font = 2'
}

crashes_on_stop() {
	local when
	sleep 60 &
	for when in at-once late; do
		install_in "crashes_on_stop_$when"
		echo "$when" > "$HOME/crashes"
		echo "old $!" > "$HOME/running"
		update_lands "a shell that crashes while stopping, and that Quickshell starts again $when, does not fail the update"
		check "no second shell is started beside it" "$(starts) $(cat "$HOME/running")" "0 again $!"
	done
	kill "$!"
}

gone() {
	install_in gone
	rm -rf "$repo"
	update_lands "a deleted UmmItOS folder is downloaded again and the update still works"
	echo 'font = mine' > "$HOME/.config/kitty/kitty.conf"
	rm -rf "$repo"
	few_downloads "a folder that is downloaded again does not download them one by one either"
}

half_cloned() {
	install_in half_cloned
	rm -rf "$repo"
	git clone -q --filter=blob:none --no-checkout "$UMMITOS_REPO" "$repo"
	mkdir -p "$repo/configs/kitty"
	echo fon > "$repo/configs/kitty/kitty.conf"
	update_lands "a download cut off while its files were written is finished by the next run"
	rm -rf "$repo"
	git init -q "$repo"
	update_lands "so is one cut off before its history arrived"
	echo mine > "$repo/configs/kitty/kitty.conf"
	rm "$repo/script/misc/release.sh"
	update
	check "a clone that lost its updater does not lose your edits" "$(cat "$repo/configs/kitty/kitty.conf")" mine
	git -C "$repo" checkout -q script/misc/release.sh
	rm "$repo/.git/index"
	update
	check "nor does one that lost its index" "$? $(cat "$repo/configs/kitty/kitty.conf")" '0 mine'
}

cut_off_near_the_end() {
	install_in cut_off_near_the_end
	rm -rf "$repo"
	mkdir "$HOME/bin"
	cat > "$HOME/bin/git" <<-'S'
		#!/bin/bash
		/usr/bin/git "$@" || exit
		[[ " $* " == *' checkout '* ]] || exit 0
		rm "$HOME"/UmmItOS*/{.git/index,script/misc/restart-shell.sh}
		kill -KILL "$PPID"
	S
	chmod +x "$HOME/bin/git"
	{ PATH=$HOME/bin:$PATH update; } 2> /dev/null
	check "a download can be cut off after its updater was written" "$?" 137
	update_lands "the next run finishes that one too"
	check "and leaves no half download behind" "$(find "$HOME" -maxdepth 1 -name 'UmmItOS*' -printf '%f ')" 'UmmItOS '
}

inside_your_repo() {
	install_in inside_your_repo
	find "$repo" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
	: > "$repo/.git/HEAD"
	git init -q "$HOME"
	echo saved > "$HOME/notes"
	git -C "$HOME" add notes
	c -C "$HOME" commit -qm notes
	echo unsaved > "$HOME/notes"
	update
	check "a damaged clone fails, and a git repo of yours around it is left alone" "$? $(cat "$HOME/notes") $(git -C "$HOME" log --format=%s) $(git -C "$HOME" tag | wc -l)" '1 unsaved notes 0'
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
	update_lands "a clone on master moves to the release, not to master"
	check "it stays on its branch" "$(git -C "$repo" branch --show-current)" master
	git -C "$repo" reset -q --hard "$old"
	(cd "$repo" && c commit -q --allow-empty -m mine)
	before=$(git -C "$repo" rev-parse HEAD)
	update
	check "a clone with commits of its own is left alone, and says so" "$? $(git -C "$repo" rev-parse HEAD) $(grep -c 'cannot move to v1.10.0' "$HOME/out")" "1 $before 1"
}

picks() {
	mkdir -p "$HOME/.config/ummitos"
	echo "channel=$1" > "$HOME/.config/ummitos/desktop.conf"
}
says() { "$HOME/release.sh" status "$repo" "$@" | sed 's/-g[0-9a-f]*$//' | tr '\n' ' '; }

channels() {
	local before
	install_in channels
	sed -i 's/default/mine/' "$HOME/.config/hypr/hyprland.lua"
	picks master
	check "with master picked, master is what it is behind" "$(says --fetch)" 'latest master have  behind master '
	update
	check "the update lands on master: clone, shell and settings" "$? $(git -C "$repo" rev-parse HEAD) $(cat "$shell/shell.qml" "$HOME/.config/hypr/hyprland/shortcuts.lua" | tr '\n' ' ')" "0 $(git -C "$tmp/origin" rev-parse master) unreleased unreleased "
	check "then nothing is behind" "$(says --fetch) $(says)" 'latest master have v1.10.0-1  have v1.10.0-1 '
	picks release
	check "with the release picked again, it says it will go back" "$(says --fetch)" 'latest v1.10.0 have v1.10.0-1 back v1.10.0 '
	update_lands "the update goes back to the release: clone, shell and settings, with nothing taken for your edit"
	check "your own monitor line is still there" "$(head -n 1 "$HOME/.config/hypr/hyprland.lua")" 'monitor = mine'
	check "then there is nothing to go back to" "$(says --fetch)" 'latest v1.10.0 have v1.10.0 '
	picks master
	update
	picks release
	echo mine >> "$repo/configs/quickshell/shell.qml"
	before=$(git -C "$repo" rev-parse HEAD)
	update
	check "going back refuses to lose an edit in the clone" "$? $(git -C "$repo" rev-parse HEAD) $(tail -n 1 "$repo/configs/quickshell/shell.qml") $(grep -c 'cannot go back to v1.10.0' "$HOME/out")" "1 $before mine 1"
	(cd "$repo" && c commit -qam mine)
	before=$(git -C "$repo" rev-parse HEAD)
	update
	check "or a commit of your own" "$? $(git -C "$repo" rev-parse HEAD) $(grep -c 'cannot go back to v1.10.0' "$HOME/out")" "1 $before 1"
	picks master
	rm -rf "$repo"
	update
	check "a deleted folder comes back on master" "$? $(git -C "$repo" rev-parse HEAD) $(cat "$shell/shell.qml")" "0 $(git -C "$tmp/origin" rev-parse master) unreleased"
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
	check "offline says so" "$? $(grep -c 'Are you online' "$HOME/out")" '1 1'
	check "it changes nothing" "$(desktop 2> /dev/null)" "$before"
	mv "$repo" "$repo.moved"
	update
	check "offline says so when the folder is gone too" "$? $(grep -c 'Are you online' "$HOME/out")" '1 1'
	"$HOME/release.sh" update "$HOME/script" 2> /dev/null
	check "a folder that is not a clone is refused" "$?" 2
}

lost_connection() {
	install_in lost_connection
	ln -s "$tmp/origin" "$HOME/origin"
	UMMITOS_REPO=file://$HOME/origin
	echo 'font = mine' > "$HOME/.config/kitty/kitty.conf"
	mkdir "$HOME/bin"
	printf '#!/bin/bash\nrm "$HOME/origin"\nexec /usr/bin/flock "$@"\n' > "$HOME/bin/flock"
	chmod +x "$HOME/bin/flock"
	before=$(desktop 2> /dev/null | tail -n +2)
	PATH=$HOME/bin:$PATH update
	check "a connection lost before the old versions arrive changes nothing, and says so" "$(lines "exit $? $(grep -c 'A download failed' "$HOME/out")" "$(desktop 2> /dev/null | tail -n +2)")" "$(lines 'exit 1 1' "$before")"
	ln -s "$tmp/origin" "$HOME/origin"
	update
	check "the next run finishes it" "$? $(cat "$shell/shell.qml") $(cat "$HOME/.config/kitty/kitty.conf")" '0 2 font = mine'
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
	update_lands "the next run finishes it"
	check "new files arrive then too" "$(ls "$HOME/.wallpaper" | paste -sd ' ')" 'a.png 香港.png'
}

cut_off() {
	install_in cut_off
	mkdir "$HOME/bin"
	printf '#!/bin/bash\n[[ $* == *nvim* ]] && kill -KILL "$PPID" || exec /usr/bin/mv "$@"\n' > "$HOME/bin/mv"
	chmod +x "$HOME/bin/mv"
	PATH=$HOME/bin:$PATH update
	check "a run cut off while it writes a file does not count as done" "$("$HOME/release.sh" status "$repo" | grep behind)" 'behind v1.10.0'
	update_lands "the next run writes that file too"
}

killed() {
	local hundredths=$1
	install_in "killed$hundredths"
	sed -i 's/default/mine/' "$HOME/.config/hypr/hyprland.lua"
	echo mine > "$shell/Gone.qml"
	bash -c 'setsid "$0" update "$1" & sleep "0.$2"; kill -KILL -- -$!; wait' "$HOME/release.sh" "$repo" "$hundredths" &> /dev/null
	update
	check "killed after 0.$hundredths s, then run again" \
		"$(lines "exit $?" "$(desktop | sed 's/ ummitos.bak.*//')" "$(head -n 1 "$HOME/.config/hypr/hyprland.lua")" "kept: $(cat "$HOME"/.config/quickshell/ummitos.bak.*/Gone.qml)")" \
		"$(lines 'exit 0' "$new" 'monitor = mine' 'kept: mine')"
}

power_cuts() {
	local n runs
	runs=$(for n in {02..80..3}; do killed "$n" 2>&1 & done; wait)
	grep -v '^ok ' <<< "$runs" || ok "killed at 27 moments and run again, it ends in the same place"
}

for one in plain edited broken crashes_on_stop gone half_cloned cut_off_near_the_end inside_your_repo branches channels links offline lost_connection locked twice unwritable cut_off; do (cd "$tmp" && "$one") > "$tmp/$one.txt" 2>&1 & done
wait
(cd "$tmp" && power_cuts) > "$tmp/power_cuts.txt" 2>&1
cat "$tmp"/{plain,edited,broken,crashes_on_stop,gone,half_cloned,cut_off_near_the_end,inside_your_repo,branches,channels,links,offline,lost_connection,locked,twice,unwritable,cut_off,power_cuts}.txt
! grep -qv '^ok ' "$tmp"/*.txt
