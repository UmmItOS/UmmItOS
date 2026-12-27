#!/usr/bin/env bash

set -u

cmd=${1:-}
repo=${2:-}
url=${UMMITOS_REPO:-https://github.com/UmmItOS/UmmItOS}
cfg=${UMMITOS_SHELL:-ummitos}
live=$HOME/.config/quickshell/$cfg
state=${XDG_STATE_HOME:-$HOME/.local/state}/ummitos
applied=refs/ummitos/applied

g() { git -C "$repo" "$@"; }

newest() { sed 's|.*/||' | grep -xE 'v[0-9]+\.[0-9]+\.[0-9]+' | sort -V | tail -n 1; }

has() { g merge-base --is-ancestor "$1" "$2" 2> /dev/null; }

linked() { [[ $live -ef $repo/configs/quickshell ]]; }

unlocked() {
	local told=0
	while [[ $(qs -c "$cfg" ipc call lock isLocked 2> /dev/null) == true ]]; do
		((told)) || echo 'The screen is locked. This goes on when you unlock it.'
		told=1
		sleep 2
	done
}

# "blob path" for every version of every file any release put on a desktop
list_shipped() {
	local sub=configs/quickshell/resources
	{
		g log --tags --remotes HEAD -m --raw --no-abbrev --no-renames --format= -- configs script iso/wallpaper
		[[ -e $repo/$sub/.git ]] &&
			git -C "$repo/$sub" log --all HEAD -m --raw --no-abbrev --no-renames --format= | sed "s|\t|\t$sub/|"
	} | awk -F '\t' '{ split($1, a, " "); if (a[4] !~ /^0+$/) print a[4], $2 }' | sort -u > "$work/shipped"
}

shipped() { grep -qxF "$(git hash-object --no-filters -- "$1") $2" "$work/shipped"; }

packages() {
	local more
	mapfile -t more < <(grep -vxFf <(g show "${base:-none}:install/packages_main" 2> /dev/null) "$repo/install/packages_main" |
		sed '/^$/d; s|.*/||' | xargs -r pacman -T)
	((${#more[@]})) || return 0
	printf 'This release also uses: %s\n' "${more[*]}"
	paru -S --needed "${more[@]}" || echo 'Not installed. Settings, Packages lists what is missing.'
}

# the replaced shell goes, unless it holds edits of yours
put_by() {
	local file keep
	keep=$live.bak.$(date +%Y%m%d-%H%M%S)
	[[ -e $live && -e $live.old ]] || return 0
	while IFS= read -r file; do
		shipped "$live.old/$file" "configs/quickshell/$file" && continue
		mv -T "$live.old" "$keep" && echo "You had edited the shell, so the old one is kept in $keep"
		return
	done < <(find "$live.old" -type f ! -name .git -printf '%P\n')
	rm -rf -- "$live.old"
}

shell() {
	local src=$repo/configs/quickshell rc
	put_by
	if ! linked && ! diff -rq "$src" "$live" &> /dev/null; then
		rm -rf -- "$live.new"
		mkdir -p "${live%/*}" && cp -RL "$src" "$live.new" || return 1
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
	fi
	put_by
	((rc != 1))
}

# the version you started from: the one your file differs from the least
nearest() {
	local blob n least=
	while read -r blob; do
		n=$(g cat-file blob "$blob" | diff - "$2" | grep -c '^[<>]')
		[[ -z $least ]] || ((n < least)) || continue
		least=$n
		near=$blob
	done < <(awk -v p="$1" 'substr($0, 42) == p { print $1 }' "$work/shipped")
}

# a folder of the same name with nothing of ours in it, such as your own Neovim config
yours() {
	local path
	[[ -d $2 && -n $(ls -A "$2") ]] || return 1
	while IFS= read -r path; do
		[[ -f $2${path#"$1"} ]] && shipped "$2${path#"$1"}" "$path" && return 1
	done < <(g ls-files -- "$1")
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
		mkdir -p "${file%/*}" && cp "$new" "$file" && put+=("$path")
	elif shipped "$file" "$path"; then
		cp "$new" "$file" && put+=("$path")
	else
		nearest "$path" "$file"
		[[ $near == "$(git hash-object --no-filters -- "$new")" ]] && return
		g cat-file blob "$near" > "$work/near"
		cp "$file" "$work/merged"
		if git merge-file -q "$work/merged" "$work/near" "$new"; then
			cmp -s "$work/merged" "$file" && return
			cp "$file" "$file.bak.$(date +%Y%m%d-%H%M%S)" && cat "$work/merged" > "$file" && put+=("$path")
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
		yours "$src" "$dest" && own="$dest $repo/$src"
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
		latest=
		[[ ${3:-} == --fetch ]] && latest=$(GIT_TERMINAL_PROMPT=0 timeout 15 git -C "$repo" ls-remote --tags --refs origin 2> /dev/null | newest)
		[[ -n $latest ]] && echo "latest $latest"
		latest=${latest:-$(g tag --list | newest)}
		echo "have $(g describe --tags --match 'v*' "$now" 2> /dev/null)"
		[[ -z $latest ]] || has "$latest" "$now" || echo "behind $latest"
		;;
	update)
		if [[ ! -e $repo ]]; then
			echo "$repo is gone, so it is downloaded again."
			tag=$(git ls-remote --tags --refs "$url" | newest)
			[[ -n $tag ]] && git clone --quiet --filter=blob:none --no-checkout "$url" "$repo" &&
				g checkout --quiet "$tag" || exit 1
		fi
		tag=$(g ls-remote --tags --refs origin | newest)
		[[ -n $tag ]] || { echo 'Could not read the releases. Are you online?' >&2; exit 1; }
		# only this tag: a first --tags on a new install is 280 MB of old wallpapers
		g rev-parse -q --verify "refs/tags/$tag" > /dev/null ||
			g fetch --progress --no-tags origin "refs/tags/$tag:refs/tags/$tag" || exit 1
		unlocked
		if ! has "$tag" HEAD; then
			if ! g merge --quiet --ff-only --autostash "$tag"; then
				echo "$repo cannot move to $tag: it has commits or files of its own (see above)." >&2
				exit 1
			fi
			if [[ -n $(g ls-files --unmerged) ]]; then
				g reset --quiet --hard
				echo "Your edits in $repo do not fit $tag. They are safe in: git -C $repo stash list"
			fi
		fi
		g submodule update --init --recursive --quiet || exit 1
		mkdir -p "$state"
		# the new release applies itself, so it can bring its own steps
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
		list_shipped
		packages
		unlocked
		shell || exit 1
		"$repo/script/misc/doctor.sh" --fix scripts > /dev/null || exit 1
		dots
		[[ ${put[*]} == *configs/hypr/* && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && hyprctl reload > /dev/null
		mkdir -p "$state"
		: > "$state/kept"
		for file in "${kept[@]}"; do echo "diff -r $file" >> "$state/kept"; done
		g update-ref "$applied" HEAD || exit 1
		echo "UmmItOS is now $(g describe --tags --match 'v*'), with ${#put[@]} config file(s) updated."
		if ((${#kept[@]})); then
			echo 'You changed these and the release did too, so they are as you left them. To compare:'
			cat "$state/kept"
		fi
		;;
	*)
		echo "usage: release.sh status|update|apply REPO" >&2
		exit 2
		;;
esac
