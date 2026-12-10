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
	git -C "$repo" archive "$1" setup.sh lib install script/misc/_tui.sh | tar -x -C "$work/src" || exit 2
else
	cp -r "$repo/setup.sh" "$repo/lib" "$repo/install" "$work/src/" || exit 2
	mkdir -p "$work/src/script/misc" && cp "$repo/script/misc/_tui.sh" "$work/src/script/misc/" || exit 2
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

# Unattended mode (UMMITOS_UNATTENDED=1): no terminal, no question, and nothing that waits for a password.
src=$work/src
un() { UMMITOS_UNATTENDED=1 PATH="$work/bin:$PATH" HOME="$work/home" timeout 30 bash -c "$@" < /dev/null 2>&1; }
check "unattended: prompt_yna answers yes" "0" "$(un "source $src/lib/common.sh; prompt_yna q >/dev/null; echo \$?" | tail -n1)"
check "unattended: prompt_yna n answers no" "1" "$(un "source $src/lib/common.sh; prompt_yna q n >/dev/null; echo \$?" | tail -n1)"
check "unattended: pause and prompt_with_default return at once" "0 dflt" "$(un "source $src/lib/common.sh; pause_and_continue; echo \$? \$(prompt_with_default q dflt)" | tail -n1)"
check "attended: prompt_yna still reads yes from stdin" "0" "$(printf 'y\n' | PATH="$work/bin:$PATH" bash -c "unset UMMITOS_UNATTENDED; source $src/lib/common.sh; prompt_yna q >/dev/null; echo \$?" 2>&1 | tail -n1)"
check "attended: prompt_yna still reads no from stdin" "1" "$(printf 'n\n' | PATH="$work/bin:$PATH" bash -c "unset UMMITOS_UNATTENDED; source $src/lib/common.sh; prompt_yna q >/dev/null; echo \$?" 2>&1 | tail -n1)"

stub clear 'exit 0'
stub paru 'echo "$*" >> "$PARU_LOG"'
rm -f "$work/paru.log"
un "export PARU_LOG=$work/paru.log; source $src/install/install-packages.sh; p=(a b); install_packages_with_paru p test" > /dev/null
check "unattended: paru gets --noconfirm" "-S --needed --noconfirm a b" "$(cat "$work/paru.log" 2> /dev/null)"

mkdir -p "$work/cfg"
stub sudo 'exit 0'
stub git 'echo "$2" >> "$MK_LOG"; mkdir -p "${@: -1}"'
stub makepkg 'echo "$*" >> "$MK_LOG"'
rm -f "$work/mk.log"
un "cd $work/cfg && export MK_LOG=$work/mk.log && source $src/lib/common.sh && command_exists() { return 1; } && check_paru" > /dev/null
check "unattended: paru comes from paru-bin, built with --noconfirm" "https://aur.archlinux.org/paru-bin.git -si --noconfirm" "$(paste -sd' ' "$work/mk.log" 2> /dev/null)"

mkdir -p "$work/cfg/dest"
echo stock > "$work/cfg/zshrc"
copy_out=$(un "source $src/lib/common.sh; $(func install/copy-config.sh safe_copy); copy_any() { echo COPIED; }; safe_copy /x $work/cfg/zshrc Thing 1 1")
check "unattended: an existing file is replaced, with a backup of it" "1 1" "$(grep -c COPIED <<< "$copy_out") $(find "$work/cfg" -name 'zshrc.bak.*' -exec grep -l stock {} + | wc -l)"
copy_out=$(un "source $src/lib/common.sh; $(func install/copy-config.sh safe_copy); copy_any() { echo COPIED; }; safe_copy /x $work/cfg/dest Thing 1 1")
check "unattended: an existing folder is merged into, not asked about" "1" "$(grep -c COPIED <<< "$copy_out")"

stub sudo 'echo "$*" >> "$SUDO_LOG"'
rm -f "$work/sudo.log"
un "export SUDO_LOG=$work/sudo.log SHELL=/bin/bash USER=tester; source $src/lib/common.sh; $(func install/copy-config.sh set_zsh_default); set_zsh_default" > /dev/null
check "unattended: chsh goes through sudo with the user" "chsh -s /usr/bin/zsh tester" "$(cat "$work/sudo.log" 2> /dev/null)"

# run_installer on stub steps; sudo -n true succeeds, no terminal.
mkdir -p "$work/cfg"
stub sudo 'exit 0'
flow() {
	un "$1; export UMMITOS_UNATTENDED=1; source $src/lib/install-flow.sh
		define_steps() { labels=(One Two Three Four); steps=(s1 s2 s3 s4); picked=(1 1 1 0); }
		$2
		run_installer"
	echo "rc=$?"
}
dry=$(flow 'export UMMITOS_DRY_RUN=1' 's1() { echo RAN1; }; s2() { echo RAN2; }; s3() { echo RAN3; }; s4() { echo RAN4; }')
check "unattended: dry run lists the picked steps in order, exits 0" "==> One ==> Two ==> Three rc=0 0" "$(grep -o '==> [A-Za-z]*\|rc=[0-9]*' <<< "$dry" | tr '\n' ' ')$(grep -c RAN <<< "$dry")"
real=$(flow ':' 's1() { echo RAN1; }; s2() { echo RAN2; return 1; }; s3() { echo RAN3; }; s4() { echo RAN4; }')
check "unattended: a failing step stops the rest and exits 1" "==> One ==> Two rc=1 RAN1 RAN2" "$(grep -o '==> [A-Za-z]*\|rc=[0-9]*' <<< "$real" | tr '\n' ' ')$(grep -o 'RAN[0-9]' <<< "$real" | tr '\n' ' ' | sed 's/ $//')"
good=$(flow ':' 's1() { :; }; s2() { :; }; s3() { :; }; s4() { echo RAN4; }')
check "unattended: all steps passing exits 0, unpicked step skipped" "rc=0 0" "$(grep -o 'rc=[0-9]*' <<< "$good") $(grep -c RAN4 <<< "$good")"
stub sudo 'exit 1'
nosudo=$(flow ':' 's1() { echo RAN1; }; s2() { :; }; s3() { :; }; s4() { :; }')
check "unattended: a sudo that asks for a password fails up front" "rc=1 0" "$(grep -o 'rc=[0-9]*' <<< "$nosudo") $(grep -c RAN1 <<< "$nosudo")"

# setup-dm's main reports the greeter's result, not the pause's: a failed greeter must fail the step.
func install/setup-dm.sh main > "$work/dmmain.sh"
dm() { UMMITOS_UNATTENDED=1 bash -c "display_manager_banner() { :; }; install_greeter() { return $1; }; enable_greetd() { return 0; }; source $work/dmmain.sh; main" > /dev/null 2>&1 < /dev/null; echo "rc=$?"; }
check "setup-dm: a failed greeter fails the step" "rc=1" "$(dm 1)"
check "setup-dm: a good greeter passes the step" "rc=0" "$(dm 0)"

exit $failed
