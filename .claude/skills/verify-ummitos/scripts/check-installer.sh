#!/usr/bin/env bash
# shellcheck disable=SC2016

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

origin=$work/UmmItOS.git
git init -q -b master "$origin"
for tag in v1.9.0 v1.10.0 v1.11.0-rc1 ''; do
	git -C "$origin" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m "${tag:-after the release}"
	[[ -z $tag ]] || git -C "$origin" -c tag.gpgsign=false tag "$tag"
done
sed "s|^repo_url=.*|repo_url='file://$origin'|" "$work/src/setup.sh" > "$work/setup.sh"
stub paru 'exit 0'
setup() { # prints the version the clone holds
	rm -rf "$work/clone" && mkdir "$work/clone"
	(cd "$work/clone" && printf 'y\ny\nn\n' | PATH="$work/bin:$PATH" bash "$work/setup.sh" > "$work/setup.log" 2>&1)
	git -C "$work/clone/UmmItOS" log -1 --format=%s 2> /dev/null || grep -o 'Cloning failed' "$work/setup.log"
}
check "setup.sh: clones the newest release, not master or a release candidate" "v1.10.0" "$(setup)"
git -C "$origin" tag -d v1.9.0 v1.10.0 > /dev/null
check "setup.sh: without a release it fails, and does not fall back to master" "Cloning failed" "$(setup)"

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

func install/install-packages.sh install_sf_pro | sed "s|/etc/pacman.conf|$work/pacman.conf|g; s|/usr/share/fonts|$work/fonts|g" > "$work/font.sh"
font() { # paru's and get-sf-pro's commands; prints the status, the [ummitos] sections and the get-sf-pro runs
	stub paru "$1"
	stub get-sf-pro "echo run >> $work/get.log; $2"
	rm -f "$work/get.log"
	un "source $src/lib/common.sh; source $work/font.sh; install_sf_pro" > /dev/null
	echo "$? $(grep -c '^\[ummitos\]$' "$work/pacman.conf") $(grep -c run "$work/get.log" 2> /dev/null)"
}
mark="mkdir -p $work/fonts/SF-Pro; touch $work/fonts/SF-Pro/.sha256"
printf '[ummitos-local]\nServer = file:///x\n' > "$work/pacman.conf"
check "font: a failed paru fails the step" "1 1 " "$(font 'exit 1' 'exit 0')"
check "font: a download pacman hid fails the step, and the repository is added once" "1 1 1" "$(font 'exit 0' 'exit 1')"
check "font: a retry that works passes the step" "0 1 1" "$(font 'exit 0' 'exit 0')"
check "font: a good install needs no retry" "0 1 " "$(font "$mark" 'exit 1')"
check "font: installed fonts are left alone" "0 1 " "$(font 'exit 1' 'exit 1')"

stub paru 'echo "$*" >> "$PARU_LOG"'
for module in i915 xe; do
	stub lsmod "printf 'Module Size Used by\n$module 1 0\n'"
	check "gpu: the $module module is an Intel GPU" 0 "$(PATH="$work/bin:$PATH" bash -c "source $src/lib/common.sh; has_intelgpu; echo \$?")"
done
stub lsmod "printf 'Module Size Used by\namdgpu 1 0\nxe_fake 1 0\n'"
check "gpu: amdgpu is not an Intel GPU" 1 "$(PATH="$work/bin:$PATH" bash -c "source $src/lib/common.sh; has_intelgpu; echo \$?")"

# the packages paru is asked for; arguments are exit statuses: amd intel nvidia multilib (0 means yes)
gpu() {
	rm -f "$work/paru.log"
	un "export PARU_LOG=$work/paru.log; source $src/install/install-packages.sh; cd $src
		has_amdgpu() { return $1; }; has_intelgpu() { return $2; }; has_nvidiagpu() { return $3; }; ensure_multilib() { return $4; }
		install_gpu_packages" > /dev/null
	[[ -f $work/paru.log ]] || return 0
	tr ' ' '\n' < "$work/paru.log" | grep -v '^-'
}
count() { grep -c -x -- "$1" <<< "$2"; }
only_amd=$(gpu 0 1 1 0)
check "gpu: an AMD GPU gets the AMD drivers and no Intel ones" "1 0" "$(count extra/vulkan-radeon "$only_amd") $(count extra/vulkan-intel "$only_amd")"
only_intel=$(gpu 1 0 1 0)
check "gpu: an Intel GPU gets the Intel drivers and video decoding, no AMD ones" "1 1 0" "$(count extra/vulkan-intel "$only_intel") $(count extra/intel-media-driver "$only_intel") $(count extra/vulkan-radeon "$only_intel")"
both=$(gpu 0 0 1 0)
check "gpu: AMD and Intel together get both, and mesa only once" "1 1 1 1" "$(count extra/vulkan-radeon "$both") $(count extra/vulkan-intel "$both") $(count extra/mesa "$both") $(count multilib/lib32-mesa "$both")"
check "gpu: no AMD or Intel GPU runs nothing" "" "$(gpu 1 1 1 0)"
check "gpu: an Nvidia GPU beside an Intel one still gets the Intel drivers" "1" "$(count extra/vulkan-intel "$(gpu 1 0 0 0)")"
no_multilib=$(gpu 1 0 1 1)
check "gpu: without multilib only the 64-bit packages are asked for" "1 0" "$(count extra/vulkan-intel "$no_multilib") $(grep -c '^multilib/' <<< "$no_multilib")"

steps_for() { # amd intel: the GPU step's tick, tag and description
	un "source $src/lib/install-flow.sh; has_amdgpu() { return $1; }; has_intelgpu() { return $2; }; is_laptop() { return 0; }; define_steps; echo \"\${picked[1]}|\${tags[1]}|\${descs[1]}\"" | tail -n1
}
check "gpu step: ticked for an Intel GPU" "1||AMD and Intel graphics drivers" "$(steps_for 1 0)"
check "gpu step: ticked for an AMD GPU" "1||AMD and Intel graphics drivers" "$(steps_for 0 1)"
check "gpu step: off with neither GPU" "0|n/a|No AMD or Intel GPU here" "$(steps_for 1 1)"

mkdir -p "$work/cfg"
stub sudo 'exit 0'
stub git 'echo "$2" >> "$MK_LOG"; mkdir -p "${@: -1}"'
stub makepkg 'echo "$*" >> "$MK_LOG"'
rm -f "$work/mk.log"
mkdir -p "$work/paru-tmp"
un "cd $work/cfg && export MK_LOG=$work/mk.log TMPDIR=$work/paru-tmp && source $src/lib/common.sh && command_exists() { return 1; } && check_paru" > /dev/null
check "unattended: paru comes from paru-bin, built with --noconfirm" "https://aur.archlinux.org/paru-bin.git 1f8f309d0a77ce6ff76d39900a0bc0a8b564cd71 -si --noconfirm" "$(paste -sd' ' "$work/mk.log" 2> /dev/null)"
check "paru: no build folder is left behind after a good build" 0 "$(find "$work/paru-tmp" -mindepth 1 | wc -l)"
stub makepkg 'exit 1'
un "cd $work/cfg && export MK_LOG=$work/mk.log TMPDIR=$work/paru-tmp && source $src/lib/common.sh && command_exists() { return 1; } && check_paru" > /dev/null
check "paru: no build folder is left behind after a failed build" 0 "$(find "$work/paru-tmp" -mindepth 1 | wc -l)"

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

func install/setup-dm.sh main > "$work/dmmain.sh"
dm() { UMMITOS_UNATTENDED=1 bash -c "display_manager_banner() { :; }; install_greeter() { return $1; }; enable_greetd() { return 0; }; source $work/dmmain.sh; main" > /dev/null 2>&1 < /dev/null; echo "rc=$?"; }
check "setup-dm: a failed greeter fails the step" "rc=1" "$(dm 1)"
check "setup-dm: a good greeter passes the step" "rc=0" "$(dm 0)"

exit $failed
