#!/usr/bin/env bash
# Upgrade UmmItOS: pick what to update in a colourful menu, watch each step
# run, then read how it went. Style: https://style.ysap.sh/

dir=${BASH_SOURCE[0]%/*}
[[ $dir == "${BASH_SOURCE[0]}" ]] && dir=.
# shellcheck source=script/misc/_ui.sh
source "$dir/_ui.sh"
# shellcheck source=script/misc/_tui.sh
source "$dir/_tui.sh"

log=$HOME/script/misc/update.log

banner=(
	'╦ ╦┌─┐┌─┐┬─┐┌─┐┌┬┐┌─┐  ╔═╗┬ ┬┌─┐┌┬┐┌─┐┌┬┐'
	'║ ║├─┘│ ┬├┬┘├─┤ ││├┤   ╚═╗└┬┘└─┐ │ ├┤ │││'
	'╚═╝┴  └─┘┴└─┴ ┴─┴┘└─┘  ╚═╝ ┴ └─┘ ┴ └─┘┴ ┴'
)
sel_title='What should be updated?'
sel_box=Updates
sel_hint='↑/↓ move · space tick · y auto-yes · p AUR first · a all · enter run'
results_ok='✔ Update complete: every step finished successfully'
choices=('Reboot now' 'Run again' 'Change the selection' 'Open a shell' 'Exit')
choice=4
results_hint='↑/↓ move · s soft reboot · enter choose · q exit'
soft=0

update_results_key() {
	[[ $key == [sS] ]] && ((choice == 0)) || return 0
	((soft = !soft))
	choice_tags[0]=
	((soft)) && choice_tags[0]='soft reboot'
}
tui_results_hook=update_results_key

yes=()
assume=0
snapshot=

# Built first and installed together, so sudo asks about once instead of after every package.
aur_upgrade=(paru -Sua --batchinstall)

# What p chose for each AUR package: ask, yes (auto-yes) or skip. Empty until p is used, and then
# a package that is not in it is skipped.
declare -A aur_want=()
# Whether p has been used, which Enter requires while the AUR row is ticked.
aur_checked=0
aur_idx=-1
aur_names=()
aur_texts=()
aur_held=0

# Fills aur_names and aur_texts with the AUR updates that are waiting. Returns 1 when they cannot be read.
aur_read() {
	local list rc line
	aur_names=()
	aur_texts=()
	aur_held=0
	list=$(LC_ALL=C timeout 60 paru -Qua --color never 2>&1)
	rc=$?
	# paru exits 1 both for nothing to update and for an error.
	((rc > 1)) && return 1
	while IFS= read -r line; do
		[[ $line == error:* ]] && return 1
		[[ $line =~ ^([^ ]+)\ ([^ ]+)\ -\>\ ([^ ]+)(\ \[ignored\])?$ ]] || continue
		if [[ -n ${BASH_REMATCH[4]} ]]; then
			((aur_held++))
			continue
		fi
		aur_names+=("${BASH_REMATCH[1]}")
		# The new version first: on a narrow terminal the end is cut off.
		aur_texts+=("${BASH_REMATCH[3]}, now ${BASH_REMATCH[2]}")
	done <<< "$list"
	return 0
}

# aur_pass ask|yes: upgrades the packages with that choice and ignores every other one waiting.
aur_pass() {
	local name n=0 skip=() opts=()
	# Read again each time, so an update that has appeared since p is ignored too.
	if ! aur_read; then
		printf '%sCould not read the AUR list, so nothing was upgraded.%s\n' "$fg_bad" "$reset"
		return 1
	fi
	for name in "${aur_names[@]}"; do
		if [[ ${aur_want[$name]:-skip} == "$1" ]]; then
			((n++))
		else
			skip+=("$name")
		fi
	done
	((n)) || return 0
	ran=1
	[[ $1 == yes ]] && opts+=(--noconfirm)
	if ((${#skip[@]})); then
		printf -v name '%s,' "${skip[@]}"
		opts+=(--ignore "${name%,}")
	fi
	"${aur_upgrade[@]}" "${opts[@]}"
}

update_repos() {
	local opts=()
	((assume)) && opts+=(--noconfirm)
	paru -Syu --repo "${opts[@]}"
}

update_aur() {
	local ran=0
	# Only what p chose, and nothing when p found nothing: an update that appears later is not upgraded unseen.
	# A package you refuse must not be followed by unattended ones, which could pull it in.
	aur_pass ask && aur_pass yes || return 1
	((ran)) || printf '%sNone of the AUR packages you picked has an update.%s\n' "$fg_mute" "$reset"
	return 0
}

update_omz() { "$HOME/.oh-my-zsh/tools/upgrade.sh"; }

update_flatpak() {
	local opts=()
	((assume)) && opts+=(-y)
	flatpak update "${opts[@]}"
}

if command -v paru &> /dev/null; then
	labels+=('pacman')
	descs+=('Official repos only')
	steps+=(update_repos)
	labels+=('AUR')
	descs+=('AUR; p first, supply-chain risk')
	steps+=(update_aur)
fi
if [[ -f $HOME/.oh-my-zsh/tools/upgrade.sh ]]; then
	labels+=('oh-my-zsh')
	descs+=('Shell framework and plugins')
	steps+=(update_omz)
fi
if command -v flatpak &> /dev/null; then
	labels+=('flatpak')
	descs+=('Flatpak apps and runtimes')
	steps+=(update_flatpak)
fi
for i in "${!steps[@]}"; do
	picked[i]=1
	yes[i]=0
	tags[i]=
	if [[ ${steps[i]} == update_aur ]]; then
		aur_idx=$i
		tags[i]='p first'
	fi
done

# Sets the AUR row (index $1) to match aur_want.
aur_show() {
	local want n=0 auto=0
	for want in "${aur_want[@]}"; do
		[[ $want == skip ]] || ((n++))
		[[ $want == yes ]] && ((auto++))
	done
	descs[$1]="$n of ${#aur_want[@]} picked"
	((auto && auto < n)) && descs[$1]+=", $auto auto-yes"
	yes[$1]=$((n > 0 && auto == n))
	tags[$1]=
	((yes[$1])) && tags[$1]='auto-yes'
	return 0
}

# y on the AUR row (index $1) after p: every picked package follows it.
aur_all() {
	local name want=ask
	((${#aur_want[@]})) || return 0
	((yes[$1])) && want=yes
	for name in "${!aur_want[@]}"; do
		[[ ${aur_want[$name]} == skip ]] || aur_want[$name]=$want
	done
	aur_show "$1"
}

# aur_version DIR COMMIT: the package version that commit builds.
aur_version() {
	git -C "$1" show "$2:.SRCINFO" 2> /dev/null | awk -F ' = ' '
		{ gsub(/^[ \t]+/, "", $1) }
		$1 == "epoch" { e = $2 ":" }
		$1 == "pkgver" { v = $2 }
		$1 == "pkgrel" { r = $2 }
		END { print e v "-" r }'
}

# aur_base DIR VERSION: the commit to compare with, or nothing when the history does not have VERSION.
aur_base() {
	local commit base=
	while IFS= read -r commit; do
		if [[ $(aur_version "$1" "$commit") == "$2" ]]; then
			# On to the oldest one, so an edit that kept the version is shown too.
			base=$commit
		elif [[ -n $base ]]; then
			break
		fi
	done < <(git -C "$1" rev-list --max-count=300 HEAD)
	printf '%s' "$base"
}

# aur_show_diff DIR NAME VERSION: what changed in the build files since VERSION, in colour. They are a stranger's, so:
# --text, or .gitattributes could hide a file; control characters become ?, or they could hide text on screen.
aur_show_diff() {
	local base
	base=$(aur_base "$1" "$3")
	{
		printf '%s: %s installed, %s is the newest\n' "$2" "$3" "$(aur_version "$1" HEAD)"
		if [[ -n $base ]]; then
			printf 'What changed in its build files since your version. Green was added, red was removed.\n\n'
		else
			printf 'Your version is not in its history, so this is every build file in full.\n\n'
			base=$(git -C "$1" hash-object -t tree /dev/null)
		fi
		git -C "$1" --no-pager diff --text --no-ext-diff --no-textconv --no-color "$base" HEAD -- . ':(exclude).SRCINFO' |
			grep . || printf 'No build file has changed.\n'
	} | LC_ALL=C tr '\000-\010\013-\037\177' '?' |
		sed -e "s/^+.*/$fg_ok&$reset/" -e "s/^-.*/$fg_bad&$reset/" -e "s/^@@.*/$fg_accent&$reset/" -e "s/^diff .*/$bold&$reset/"
}

# r in the AUR list: read what changed in a package before upgrading it. It is downloaded apart from paru's own
# copy, so paru still shows its review.
aur_diff() {
	local name=$1 work dirs
	if ! command -v less > /dev/null; then
		note='Install less to read the changes.'
		return
	fi
	note="Downloading $name..."
	tui_draw_select
	note=
	# Inside notices_dir, which goes when the updater ends.
	work=$(mktemp -d "$notices_dir/review.XXXXXX")
	(cd "$work" && GIT_TERMINAL_PROMPT=0 timeout 60 paru -G --color never -- "$name") &> /dev/null < /dev/null
	# The folder has the name of the base package, which can differ.
	dirs=("$work"/*/.git)
	if [[ -d ${dirs[0]} ]]; then
		# Ctrl+C in less must not end the updater.
		trap : INT
		tui_leave
		# No -S or -F: they would cut off long lines, and close a short text at once.
		aur_show_diff "${dirs[0]%/.git}" "$name" "$(pacman -Q -- "$name" | cut -d ' ' -f 2)" |
			LESS='' LESSOPEN='' LESSSECURE=1 less -R '-P?e(end) .space or arrows to scroll, / to search, q to go back to the list'
		tui_enter
		trap 'exit 130' INT
	else
		note="Could not download $name. Are you online?"
	fi
	rm -rf -- "$work"
}

# In the AUR list: r reviews a package, and y sets auto-yes for that package only.
aur_key() {
	if [[ $1 == [rR] ]]; then
		aur_diff "${labels[cursor]}"
		return 0
	fi
	[[ $1 == [yY] ]] || return 0
	((yes[cursor] = !yes[cursor]))
	tags[cursor]=
	((yes[cursor])) && tags[cursor]='auto-yes'
	return 0
}

# The AUR list, in the same checklist: its variables are local here, so the main one keeps its own.
# Fills aur_want on Enter; returns 1 on q.
aur_pick() {
	local start=$1 i want
	local labels=("${aur_names[@]}") descs=("${aur_texts[@]}") picked=() yes=() tags=()
	local cursor=0 sel_info_title='How to use' tui_idle_hook='' tui_enter_hook='' tui_poll='' tui_key_hook=aur_key
	local sel_title='Which AUR packages should be upgraded?' sel_box='AUR packages'
	local sel_hint='↑/↓ move · space tick · r review · y auto-yes · enter keep · q back'
	local sel_info=(
		'warn|Anyone can publish to the AUR, and malware has been found there'
		'mute|space  upgrade this package, or leave it; a for all of them'
		'mute|r      review what changed since your version'
		'warn|y      auto-yes: paru asks nothing and skips its own review'
		'mute|enter  keep these choices; enter again starts the upgrade'
		'mute|q      go back and change nothing'
	)
	((aur_held)) && sel_title+=" ($aur_held held back by IgnorePkg)"
	for i in "${!labels[@]}"; do
		want=${aur_want[${labels[i]}]:-$start}
		picked[i]=1
		[[ $want == skip ]] && picked[i]=0
		yes[i]=0
		tags[i]=
		[[ $want == yes ]] && yes[i]=1 && tags[i]='auto-yes'
	done
	tui_select || return 1
	aur_want=()
	for i in "${!labels[@]}"; do
		want=ask
		((yes[i])) && want=yes
		((picked[i])) || want=skip
		aur_want[${labels[i]}]=$want
	done
}

# p on the AUR row: choose which packages to upgrade, and which of them run on auto-yes.
aur_review() {
	local row=$cursor start=ask
	((yes[row])) && start=yes
	note='Reading the AUR list...'
	tui_draw_select
	note=
	if ! aur_read; then
		note='Could not read the AUR list. Are you online?'
	elif ((${#aur_names[@]} == 0)); then
		note='No AUR updates are waiting.'
		aur_checked=1
		descs[row]='nothing waiting'
		tags[row]=
	elif aur_pick "$start"; then
		note=
		aur_checked=1
		picked[row]=1
		aur_show "$row"
	else
		note='Nothing changed.'
	fi
}

# Enter does not run the AUR step before p: its packages are written by anyone, and malware has been found among them.
update_enter() {
	((aur_idx >= 0 && picked[aur_idx] && !aur_checked)) || return 0
	cursor=$aur_idx
	note='AUR can hold malware: press p, choose and review first.'
	return 1
}
tui_enter_hook=update_enter

# y toggles auto-yes on the row, p picks AUR packages; n leaves, like q.
update_key() {
	case $1 in
		y | Y)
			if [[ ${steps[cursor]} == update_omz ]]; then
				note='oh-my-zsh has nothing to confirm.'
			else
				((yes[cursor] = !yes[cursor]))
				tags[cursor]=
				((yes[cursor])) && tags[cursor]='auto-yes'
				[[ ${steps[cursor]} == update_aur ]] && aur_all "$cursor"
			fi
			;;
		p | P)
			if [[ ${steps[cursor]} == update_aur ]]; then
				aur_review
			else
				note='p picks packages on the AUR row only.'
			fi
			;;
		r | R) note='Press p on the AUR row first, then r on a package.' ;;
		n | N) exit 0 ;;
	esac
}
tui_key_hook=update_key

update_step() {
	assume=${yes[$1]}
}
tui_step_hook=update_step

# Fills the results screen's Status box: how this run went, the run before
# it, what is still waiting to update, and whether a reboot is due.
update_status() {
	local when=$1 before=$2 list rc repo=0 aur=0 flat=0 left
	local checked=1 text up new gone
	results_info=()
	results_ok='✔ Update complete: every step finished successfully'
	printf '\n%sChecking what is left to update...%s\n' "$fg_mute" "$reset"
	if command -v checkupdates &> /dev/null; then
		list=$(checkupdates 2> /dev/null)
		rc=$?
		# 2 is "nothing to update"; anything else but 0 is a failed check.
		if ((rc == 0)); then
			repo=$(wc -l <<< "$list")
		elif ((rc != 2)); then
			checked=0
		fi
	fi
	if command -v paru &> /dev/null; then
		list=$(paru -Qua 2> /dev/null)
		[[ -n $list ]] && aur=$(wc -l <<< "$list")
	fi
	if command -v flatpak &> /dev/null; then
		list=$(flatpak remote-ls --updates 2> /dev/null)
		[[ -n $list ]] && flat=$(wc -l <<< "$list")
	fi
	left=$((repo + aur + flat))
	if ((failures)); then
		results_info+=("bad|This run: $failures step(s) failed, ${total_secs}s, at ${when#* }")
	else
		results_info+=("ok|This run: finished in ${total_secs}s, at ${when#* }")
	fi
	if [[ -s $snapshot ]]; then
		read -r up new gone < <(pacman -Q | awk -v old="$snapshot" '
			BEGIN { while ((getline l < old) > 0) { split(l, a, " "); was[a[1]] = a[2] } }
			{ if (!($1 in was)) n++; else if (was[$1] != $2) u++; seen[$1] = 1 }
			END { for (k in was) if (!(k in seen)) g++; print u + 0, n + 0, g + 0 }')
		if ((up + new + gone)); then
			results_info+=("ok|Packages: $up upgraded, $new new, $gone removed")
		else
			results_info+=('mute|Packages: none changed, they were already current')
		fi
	fi
	[[ -n $before ]] && results_info+=("mute|Run before: $before")
	if ((!checked)); then
		results_info+=('warn|Could not check what is left (offline?)')
	elif ((left)); then
		text="$left update(s) still waiting: $repo repo, $aur AUR"
		((flat)) && text+=", $flat flatpak"
		results_info+=("warn|$text")
		results_ok='! Steps finished, but updates are still waiting'
	else
		results_info+=('ok|Nothing left to update')
	fi
	# A replaced kernel removes the modules of the one that is running.
	if [[ ! -d /usr/lib/modules/$(uname -r) ]]; then
		results_info+=('warn|Reboot needed: a new kernel was installed')
	fi
}

run_steps() {
	local when before
	snapshot=$(mktemp)
	pacman -Q > "$snapshot" 2> /dev/null
	tui_run
	tui_stamp when
	before=$(tail -n 1 "$log" 2> /dev/null)
	before=${before#*> }
	before=${before/: / - }
	if ((failures)); then
		printf '<ERROR> %s: upgrade had %d failed step(s), %ds\n' \
			"$when" "$failures" "$total_secs" >> "$log"
		say Update 'Update did not finish' \
			"A step failed after $total_secs seconds." critical
	else
		printf '<NOTICE> %s: upgrade completed in %ds\n' \
			"$when" "$total_secs" >> "$log"
		say Update 'System updated' "Finished in $total_secs seconds."
	fi
	update_status "$when" "$before"
	rm -f -- "$snapshot"
	tui_wait
}

countdown_reboot() {
	local s verb=reboot what=Rebooting note=
	# A soft reboot keeps the running kernel, whose modules a kernel update removed.
	if ((soft)) && [[ ! -d /usr/lib/modules/$(uname -r) ]]; then
		soft=0
		note='A new kernel was installed, so this is a full reboot.'
	fi
	if ((soft)); then
		verb='soft-reboot'
		what='Soft rebooting'
		note='Userspace restarts; the kernel and firmware stay as they are.'
	fi
	say Update "$what" "The system will ${verb/-/ } in 5 seconds." critical
	for s in 5 4 3 2 1; do
		tui_measure
		out=$'\e[H\e[2J\n\n'
		tui_emit "${fg_warn}${bold}$what in $s..."
		[[ -n $note ]] && tui_emit "${fg_mute}$note"
		tui_emit "${fg_mute}Press Ctrl+C to cancel."
		tui_flush
		sleep 1
	done
	tui_leave
	systemctl "$verb"
}

if [[ ! -t 0 || ! -t 1 ]]; then
	echo 'update.sh needs a terminal.' >&2
	exit 1
fi

# The notices are fetched while the checklist is already on screen.
notices_dir=$(mktemp -d)
("$dir/advisories.sh" > "$notices_dir/rows" 2> /dev/null; : > "$notices_dir/done") &
sel_info=('mute|Checking the Arch news...')
tui_poll=0.3

update_idle() {
	[[ -e $notices_dir/done ]] || return 1
	mapfile -t sel_info < "$notices_dir/rows"
	((${#sel_info[@]})) || sel_info=('mute|No news to show')
	tui_poll=
	return 0
}
tui_idle_hook=update_idle

tui_start
trap 'tui_leave; rm -rf -- "$notices_dir"' EXIT

if ((${#steps[@]} == 0)); then
	tui_message 'Nothing on this system to update from here.'
	exit 0
fi

while true; do
	tui_enter
	tui_select || exit 0
	action=again
	while [[ $action == again ]]; do
		run_steps
		soft=0
		choice_tags=()
		tui_results
		case $chosen in
			0) action=reboot ;;
			1) action=again ;;
			2) action=menu ;;
			3) action=shell ;;
			*) action='exit' ;;
		esac
	done
	case $action in
		reboot) countdown_reboot ;;
		shell)
			tui_leave
			exec "${SHELL:-/bin/bash}"
			;;
		exit) exit 0 ;;
	esac
done
