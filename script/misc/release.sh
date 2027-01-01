#!/usr/bin/env bash

set -u

cmd=${1:-}
repo=${2:-}
url=${UMMITOS_REPO:-https://github.com/UmmItOS/UmmItOS}
cfg=${UMMITOS_SHELL:-ummitos}
live=$HOME/.config/quickshell/$cfg
state=${XDG_STATE_HOME:-$HOME/.local/state}/ummitos
applied=refs/ummitos/applied
# under refs/remotes, so list_shipped counts its files as ours, in older releases too
master=refs/remotes/ummitos/master
# picked on Settings, Update; empty until someone picks, and then the clone never goes back
channel=$(sed -n 's/^channel=//p' "${XDG_CONFIG_HOME:-$HOME/.config}/ummitos/desktop.conf" 2> /dev/null)

# without --git-dir, a damaged clone makes git use a repo around it, such as dotfiles kept in the home folder
g() { git -c core.quotePath=false -C "$repo" --git-dir=.git "$@"; }

newest() { sed 's|.*/||' | grep -xE 'v[0-9]+\.[0-9]+\.[0-9]+' | sort -V | tail -n 1; }

newest_online() { GIT_TERMINAL_PROMPT=0 timeout 30 git ls-remote --tags --refs "$url" | newest; }

master_online() { GIT_TERMINAL_PROMPT=0 timeout 30 git ls-remote "$url" refs/heads/master | cut -f 1; }

has() { g merge-base --is-ancestor "$1" "$2" 2> /dev/null; }

linked() { [[ $live -ef $repo/configs/quickshell ]]; }

# a power cut leaves git's lock files behind, and with no git at work in this clone nothing else removes them
clear_locks() {
	local pid
	for pid in $(pgrep -x git); do
		[[ $(readlink "/proc/$pid/cwd")/ == "$(realpath -- "$repo")"/* ]] && return
	done
	find "$repo/.git" -name '*.lock' -type f -delete
}

unlocked() {
	local told=0
	while [[ $(qs -c "$cfg" ipc call lock isLocked 2> /dev/null) == true ]]; do
		((told)) || echo 'The screen is locked. This goes on when you unlock it.'
		told=1
		sleep 2
	done
}

list_shipped() {
	local sub=configs/quickshell/resources
	{
		g log --tags --remotes HEAD -m --raw --no-abbrev --no-renames --format= -- configs script iso/wallpaper
		[[ -e $repo/$sub/.git ]] &&
			git -C "$repo/$sub" log --all HEAD -m --raw --no-abbrev --no-renames --format= | sed "s|\t|\t$sub/|"
	} | awk -F '\t' '{ split($1, a, " "); if (a[4] !~ /^0+$/) print a[4] "\t" $2 }' | sort -u > "$work/shipped"
}

shipped() { grep -qxF "$(git hash-object --no-filters -- "$1")"$'\t'"$2" "$work/shipped"; }

packages() {
	local more
	mapfile -t more < <(grep -vxFf <(g show "${base:-none}:install/packages_main" 2> /dev/null) "$repo/install/packages_main" |
		sed '/^$/d; s|.*/||' | xargs -r pacman -T)
	((${#more[@]})) || return 0
	printf 'This version also uses: %s\n' "${more[*]}"
	paru -S --needed "${more[@]}" || echo 'Not installed. Settings, Packages lists what is missing.'
}

drop_old_unless_edited() {
	local file keep
	keep=$live.bak.$(date +%Y%m%d-%H%M%S)
	[[ -e $live && -e $live.old ]] || return 0
	while IFS= read -r file; do
		shipped "$live.old/$file" "configs/quickshell/$file" && continue
		mv -T "$live.old" "$keep" && echo "You had edited the shell, so the old one is kept in $keep"
		return
	done < <(find -H "$live.old" -type f ! -name .git -printf '%P\n')
	rm -rf -- "$live.old"
}

undo_interrupted_swap() {
	[[ -e $live.old ]] && ! linked || return 0
	rm -rf -- "$live.new"
	[[ ! -e $live ]] || mv -T "$live" "$live.new" || return 1
	mv -T "$live.old" "$live"
}

shell() {
	local src=$repo/configs/quickshell rc
	undo_interrupted_swap || return 1
	if ! linked && ! diff -rq --no-dereference "$src/" "$live/" &> /dev/null; then
		rm -rf -- "$live.new"
		mkdir -p "${live%/*}" && cp -R "$src" "$live.new" || return 1
		[[ ! -e $live ]] || mv -T "$live" "$live.old" || return 1
		mv -T "$live.new" "$live" || return 1
	elif [[ $base == "$(g rev-parse HEAD)" ]]; then
		return 0
	fi
	"$repo/script/misc/restart-shell.sh" "$cfg"
	rc=$?
	if ((rc == 1)) && [[ -e $live.old ]]; then
		mv -T "$live" "$live.new" && mv -T "$live.old" "$live" && rm -rf -- "$live.new"
		"$repo/script/misc/restart-shell.sh" "$cfg"
		echo 'The new shell did not start, so your old one is back.'
	elif ((rc == 1)); then
		echo "The shell did not start. To go back: git -C $repo reset --keep ${base:-ORIG_HEAD} && $repo/script/misc/restart-shell.sh"
	fi
	drop_old_unless_edited
	((rc != 1))
}

write_whole() {
	local to
	to=$(realpath -m -- "$2")
	mkdir -p "${to%/*}" && cp -- "$1" "$to.ummitos-new" && mv -f -- "$to.ummitos-new" "$to" && return
	rm -f -- "$to.ummitos-new"
	failed=1
	return 1
}

replace_scripts() {
	local path file keep
	while IFS= read -r path; do
		file=$HOME/$path
		[[ -f $file && ! $file -ef $repo/$path ]] || continue
		shipped "$file" "$path" && continue
		keep=$file.bak.$(date +%Y%m%d-%H%M%S)
		cp -- "$file" "$keep" || return 1
		echo "You had edited $path, so your version is kept in $keep"
	done < <(g ls-files -- script)
	"$repo/script/misc/doctor.sh" --fix scripts > /dev/null
}

nearest_shipped() {
	local blob n near='' least=
	while read -r blob; do
		n=$(g cat-file blob "$blob" | diff - "$2" | grep -c '^[<>]')
		[[ -z $least ]] || ((n < least)) || continue
		least=$n
		near=$blob
	done < <(awk -F '\t' -v p="$1" '$2 == p { print $1 }' "$work/shipped")
	echo "$near"
}

only_yours() {
	local path
	[[ -d $2 && -n $(ls -A -I '*.ummitos-new' "$2") ]] || return 1
	while IFS= read -r path; do
		[[ -f $2${path#"$1"} ]] && shipped "$2${path#"$1"}" "$path" && return 1
	done < <(cut -f 2 "$work/shipped" | grep -F "$1/" | sort -u)
	return 0
}

place() {
	local path=$1 file=$2 new=$repo/$1 near=
	cmp -s "$new" "$file" && return
	if [[ ! -e $file ]]; then
		[[ -n $base ]] && g cat-file -e "$base:$path" 2> /dev/null && return
		if [[ -n $own ]]; then
			[[ ${kept[*]} == *"$own" ]] || kept+=("$own")
			return
		fi
		write_whole "$new" "$file" && put+=("$path")
	elif shipped "$file" "$path"; then
		write_whole "$new" "$file" && put+=("$path")
	else
		near=$(nearest_shipped "$path" "$file")
		if [[ $near == "$(git hash-object --no-filters -- "$new")" ]]; then
			near=$(g rev-parse -q --verify "${base:-none}:$path") || return
		fi
		if ! g cat-file blob "$near" > "$work/near" || ! cp "$file" "$work/merged"; then
			failed=1
		elif git merge-file -q "$work/merged" "$work/near" "$new"; then
			cmp -s "$work/merged" "$file" && return
			cp "$file" "$file.bak.$(date +%Y%m%d-%H%M%S)" && write_whole "$work/merged" "$file" && put+=("$path") || failed=1
		else
			kept+=("$file $new")
		fi
	fi
}

dots() {
	local src dest path own
	while IFS='|' read -r src dest; do
		[[ $src == configs/quickshell || $src == script ]] && continue
		dest=$HOME/$dest
		own=
		[[ $src != iso/wallpaper ]] && only_yours "$src" "$dest" && own="$dest $repo/$src"
		while IFS= read -r path; do
			place "$path" "$dest${path#"$src"}"
		done < <(g ls-files -- "$src")
	done < "$repo/iso/copy-list"
}

[[ $cmd == update && ! -e $repo ]] || [[ -e $repo/.git ]] ||
	{ echo "release: ${repo:-no folder given} is not a clone" >&2; exit 2; }

case $cmd in
	status)
		if linked; then now=HEAD; else now=$applied; fi
		tip=
		if [[ $channel == master ]]; then
			[[ ${3:-} == --fetch ]] && tip=$(master_online 2> /dev/null)
			[[ -n $tip ]] && echo 'latest master'
			tip=${tip:-$(g rev-parse -q --verify "$master")}
			name=master
		else
			[[ ${3:-} == --fetch ]] && tip=$(newest_online 2> /dev/null)
			[[ -n $tip ]] && echo "latest $tip"
			tip=${tip:-$(g tag --list | newest)}
			name=$tip
		fi
		echo "have $(g describe --tags --match 'v*' "$now" 2> /dev/null)"
		if [[ -n $tip ]] && ! has "$tip" "$now"; then
			echo "behind $name"
		elif [[ -n $tip && $channel == release ]] && ! has "$now" "$tip"; then
			echo "back $name"
		fi
		;;
	update)
		tag=$(newest_online)
		[[ -n $tag ]] || { echo 'Could not read the releases. Are you online?' >&2; exit 1; }
		to=$tag
		refs=("refs/tags/$tag:refs/tags/$tag")
		[[ $channel == master ]] && to=$master
		[[ -n $channel ]] && refs+=("+refs/heads/master:$master")
		if [[ ! -e $repo ]]; then
			echo "$repo is gone, so it is downloaded again."
			rm -rf -- "$repo.ummitos-new"
			git clone --quiet --filter=blob:none --no-checkout "$url" "$repo.ummitos-new" &&
				git -C "$repo.ummitos-new" checkout --quiet "$tag" &&
				mv -T -- "$repo.ummitos-new" "$repo" || exit 1
		fi
		clear_locks
		if [[ $(g rev-parse --is-shallow-repository) == true ]]; then
			g fetch --progress --no-tags --unshallow --filter=blob:none "$url" "${refs[@]}" || exit 1
		elif [[ -n $channel ]] || ! g rev-parse -q --verify "refs/tags/$tag" > /dev/null; then
			g fetch --progress --no-tags "$url" "${refs[@]}" || exit 1
		fi
		unlocked
		# nothing tracked and no updater: an older updater's download, cut off before git finished writing its files
		if [[ -z $(g ls-files) && ! -e $repo/script/misc/release.sh ]]; then
			g checkout --quiet --force "$tag" || exit 1
		fi
		if [[ $channel == release ]] && has "$tag" HEAD && ! has HEAD "$tag"; then
			if ! has HEAD "$master" || ! g reset --quiet --keep "$tag"; then
				echo "$repo cannot go back to $tag: it has commits or edits of its own." >&2
				exit 1
			fi
		elif ! has "$to" HEAD; then
			if ! g merge --quiet --ff-only --autostash "$to"; then
				echo "$repo cannot move to ${to##*/}: it has commits or files of its own (see above)." >&2
				exit 1
			fi
			if [[ -n $(g ls-files --unmerged) ]]; then
				g reset --quiet --hard
				echo "Your edits in $repo do not fit ${to##*/}. They are safe in: git -C $repo stash list"
			fi
		fi
		g submodule update --init --recursive --quiet || exit 1
		mkdir -p "$state"
		flock --nonblock --close --conflict-exit-code 75 "$state/update.lock" "$repo/script/misc/release.sh" apply "$repo"
		rc=$?
		((rc == 75)) && echo 'Another window is updating UmmItOS already.' >&2
		exit "$rc"
		;;
	apply)
		base=$(g rev-parse -q --verify "$applied")
		work=$(mktemp -d)
		trap 'rm -rf -- "$work"' EXIT
		put=()
		kept=()
		failed=0
		list_shipped || exit 1
		# reading a missing blob downloads that one alone; pack-objects fetches all of them in one request
		awk -F '\t' '$2 ~ "^configs/" && $2 !~ "^configs/quickshell/" { print $1 }' "$work/shipped" |
			g pack-objects -q --stdout > /dev/null ||
			{ echo 'A download failed, so your config files were not touched. Check your connection and update again.' >&2; exit 1; }
		packages
		unlocked
		shell || exit 1
		replace_scripts || exit 1
		dots
		[[ ${put[*]} == *configs/hypr/* && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && hyprctl reload > /dev/null
		: > "$state/kept"
		for file in "${kept[@]}"; do echo "diff -r $file" >> "$state/kept"; done
		((failed)) && { echo 'Not every file could be written (see above). Solve that, then update again.' >&2; exit 1; }
		g update-ref "$applied" HEAD || exit 1
		echo "UmmItOS is now $(g describe --tags --match 'v*'), with ${#put[@]} config file(s) updated."
		if ((${#kept[@]})); then
			echo 'These hold something UmmItOS did not ship, so they are as you left them. To compare:'
			cat "$state/kept"
		fi
		;;
	*)
		echo "usage: release.sh status|update|apply REPO" >&2
		exit 2
		;;
esac
