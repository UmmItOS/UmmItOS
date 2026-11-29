#!/usr/bin/env bash
# shellcheck disable=SC2016
# check-installer.sh: installer prompts end, a failed download is never a success, and a switch leaves one login manager.
# Everything runs on a copy with stub commands, and systemctl only on a scratch root.
# Usage: check-installer.sh [revision]   (exit 0 = all hold; a revision tests that commit's code)

repo=$(cd "$(dirname "$0")/../../../.." && pwd)
work=$(mktemp -d) || exit 2
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/src" "$work/bin" "$work/home"
if [[ -n ${1:-} ]]; then
	git -C "$repo" archive "$1" setup.sh lib install | tar -x -C "$work/src" || exit 2
else
	cp -r "$repo/setup.sh" "$repo/lib" "$repo/install" "$work/src/" || exit 2
fi

failed=0
check() {
	if [[ $2 == "$3" ]]; then echo "ok   $1"; else
		echo "FAIL $1: expected '$2', got '$3'"
		failed=1
	fi
}
stub() {
	printf '#!/bin/bash\n%s\n' "$2" > "$work/bin/$1"
	chmod +x "$work/bin/$1"
}
# One function's text, since sourcing the script would run its main.
func() { sed -n "/^$2() {/,/^}/p" "$work/src/$1"; }

for file in lib/common.sh setup.sh; do
	func "$file" prompt_yna > "$work/prompt.sh"
	ask() {
		printf %b "$1" | timeout 2 bash -c 'source "$1"; prompt_yna q' _ "$work/prompt.sh" > /dev/null 2>&1
		echo $?
	}
	check "$file: end of input means no" 1 "$(ask '')"
	check "$file: a bad answer, then end of input, means no" 1 "$(ask 'x\n')"
	check "$file: yes without a newline" 0 "$(ask 'y')"
	check "$file: a bad answer, then yes" 0 "$(ask 'x\ny\n')"
	check "$file: no" 1 "$(ask 'n\n')"
done

stub zsh 'exit 0'
stub git 'echo "$*" >> "$GIT_LOG"'
omz() {
	stub curl "$1"
	rm -f "$work/git.log"
	out=$(HOME="$work/home" ZSH_CUSTOM='' GIT_LOG="$work/git.log" PATH="$work/bin:$PATH" bash "$work/src/install/oh-my-zsh.sh" 2>&1 < /dev/null)
	echo "$? $(grep -c 'installed successfully' <<< "$out") $([[ -e $work/git.log ]] && echo cloned || echo stopped)"
}
check "oh-my-zsh: a failed download fails and stops" "1 0 stopped" "$(omz 'exit 22')"
check "oh-my-zsh: an empty download fails and stops" "1 0 stopped" "$(omz 'exit 0')"
check "oh-my-zsh: a failed installer fails and stops" "1 0 stopped" "$(omz 'echo exit 3')"
check "oh-my-zsh: a good install goes on" "0 1 cloned" "$(omz 'echo true')"

real=$(command -v systemctl)
link=/etc/systemd/system/display-manager.service
stub sudo 'exec "$@"'
stub systemctl "[[ -e $work/broken && \$* == 'enable greetd.service' ]] && exit 1; exec $real --root=$work/root \"\$@\""
stub readlink "args=(); for a; do [[ \$a == $link ]] && a=$work/root$link; args+=(\"\$a\"); done; exec /usr/bin/readlink \"\${args[@]}\""
func install/setup-dm.sh enable_greetd > "$work/dm.sh"
switch_from() {
	rm -rf "$work/root"
	mkdir -p "$work/root/usr/lib/systemd/system" "$work/root/etc/systemd/system"
	for unit in gdm sddm ly greetd; do
		printf '[Service]\nExecStart=/bin/true\n[Install]\nAlias=display-manager.service\n' > "$work/root/usr/lib/systemd/system/$unit.service"
	done
	[[ -z $1 ]] || "$real" --root="$work/root" enable "$1.service" 2> /dev/null
	PATH="$work/bin:$PATH" bash -c 'prompt_yna() { return 0; }; source "$1"; enable_greetd' _ "$work/dm.sh" > /dev/null 2>&1
	echo "$? $(basename "$(/usr/bin/readlink "$work/root$link")")"
}
for old in '' gdm sddm ly; do
	check "login manager: from '${old:-none}' to greetd" "0 greetd.service" "$(switch_from "$old")"
done
touch "$work/broken"
check "login manager: a failed switch keeps the old one" "1 sddm.service" "$(switch_from sddm)"

exit $failed
