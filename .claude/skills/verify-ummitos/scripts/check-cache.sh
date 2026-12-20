#!/usr/bin/env bash
# shellcheck disable=SC2016

# script/misc/cache.sh on a scratch HOME with stub sudo, docker and notify-send: never the real caches.

repo=$(cd "$(dirname "$0")/../../../.." && pwd)
work=$(mktemp -d) || exit 2
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/home/.cache" "$work/pkg"
export UMMITOS_PACMAN_CACHE="$work/pkg"
script="$repo/script/misc/cache.sh"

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
cache() { HOME="$work/home" XDG_CACHE_HOME="$work/home/.cache" PATH="$work/bin:$PATH" "$script" "$@" < /dev/null 2>&1; }
cache_enter() { printf '\n' | HOME="$work/home" XDG_CACHE_HOME="$work/home/.cache" PATH="$work/bin:$PATH" "$script" "$@" 2>&1; }
fill() { # folder: a few files, one read-only, in a nested folder
	mkdir -p "$1/a/b"
	head -c 5000 /dev/zero > "$1/a/b/file"
	head -c 3000 /dev/zero > "$1/top"
	chmod 444 "$1/top"
}
listed() { cache scan | cut -f1 | paste -sd' '; }

stub notify-send 'echo "$*" >> "$NOTICE_LOG"'
# a dry run names its candidates (old-1 is on both lists); anything else is logged
stub paccache 'if [[ " $* " == *" -dvk1 "* ]]; then printf "==> Candidate packages:\n%s\n" ${CANDIDATES_K1:-}; elif [[ " $* " == *" -dvuk0 "* ]]; then printf "==> Candidate packages:\n%s\n" ${CANDIDATES_UK0:-}; else echo paccache "$@" >> "$SUDO_LOG"; fi'
stub docker 'exit 1'
export NOTICE_LOG="$work/notice.log"

ids=$("$script" ids | paste -sd' ')
check "ids: every cache is listed once" "$ids" "$(tr ' ' '\n' <<< "$ids" | awk '!s[$0]++' | paste -sd' ')"

check "scan: nothing in an empty home (docker unreachable)" "" "$(listed)"

# pacman counts what the clean deletes (the union of both lists), not the folder: keep-1.pkg.tar.zst stays
for f in old-1:1000 old-2:2000 gone-1:4000 keep-1:8000; do head -c "${f#*:}" /dev/zero > "$work/pkg/${f%:*}-1-1-x86_64.pkg.tar.zst"; done
check "scan: pacman holds only files the clean would delete, with sudo" "pacman	7000	1" "$(CANDIDATES_K1="old-1-1-1-x86_64.pkg.tar.zst old-2-1-1-x86_64.pkg.tar.zst" CANDIDATES_UK0="gone-1-1-1-x86_64.pkg.tar.zst old-1-1-1-x86_64.pkg.tar.zst" cache scan)"
check "scan: a pacman folder with nothing to prune is no row" "" "$(listed)"

fill "$work/home/.cache/paru"
fill "$work/home/.cache/go-build"
fill "$work/home/.npm/_cacache"
mkdir -p "$work/home/.cache/yarn"
check "scan: lists the folders that hold something, not an empty one" "paru npm go" "$(listed | tr ' ' '\n' | grep -E '^(paru|npm|go|yarn)$' | paste -sd' ')"
check "scan: a size and no sudo for a folder in the home" "paru 1 0" "$(cache scan | awk -F'\t' '$1=="paru" {print $1, ($2 >= 8000), $3}')"

# docker: Images and Build Cache reclaimable count, Local Volumes never (the two columns the script asks for)
stub docker 'cat <<EOF
Images|2.827GB (99%)
Containers|0B
Local Volumes|316.3MB (100%)
Build Cache|33.36MB
EOF'
check "scan: docker counts reclaimable images and build cache, not volumes" "2860360000" "$(cache scan | awk -F'\t' '$1=="docker" {print $2}')"
stub docker 'exit 1'
check "scan: no docker row when the daemon cannot be reached" "" "$(cache scan | awk -F'\t' '$1=="docker"')"

# dry run: nothing is removed, nothing is asked
out=$(UMMITOS_DRY_RUN=1 cache clean paru go)
check "dry run: prints what it would run" "would run: find $work/home/.cache/paru -mindepth 1 -delete" "$(grep 'paru' <<< "$out" | grep 'would run')"
check "dry run: removes nothing" "yes yes" "$([[ -f $work/home/.cache/paru/a/b/file ]] && echo yes) $([[ -f $work/home/.cache/go-build/top ]] && echo yes)"

# an unknown id stops before anything is removed
mkdir -p "$work/home/.cache/other" && echo keep > "$work/home/.cache/other/file"
cache clean paru nope > /dev/null
check "clean: an unknown id is refused (exit 2)" 2 "$?"
check "clean: ... and nothing was removed before it" yes "$([[ -f $work/home/.cache/paru/a/b/file ]] && echo yes)"
cache clean > /dev/null
check "clean: no id is refused (exit 2)" 2 "$?"

# the real clean, on the scratch home
cache_enter clean paru go > /dev/null
check "clean: the chosen folders are empty, read-only files included" "0 0" "$(find "$work/home/.cache/paru" -mindepth 1 | wc -l) $(find "$work/home/.cache/go-build" -mindepth 1 | wc -l)"
check "clean: the folders themselves stay" "yes yes" "$([[ -d $work/home/.cache/paru ]] && echo yes) $([[ -d $work/home/.cache/go-build ]] && echo yes)"
check "clean: a cache that was not chosen is untouched" yes "$([[ -f $work/home/.npm/_cacache/a/b/file ]] && echo yes)"
check "clean: a folder that is no cache is untouched" keep "$(cat "$work/home/.cache/other/file")"
check "clean: one notice, from Cache, says what was freed" 1 "$(grep -c -- '-a Cache .*Caches cleaned Freed [0-9.]*[KM]B' "$work/notice.log")"

# pacman: sudo asks first (sudo -v), then the clean; a refused password cleans nothing
stub sudo 'echo "sudo $*" >> "$SUDO_LOG"; [[ $1 == -v ]] && exit "${SUDO_RC:-0}"; "$@"'
export SUDO_LOG="$work/sudo.log"
rm -f "$SUDO_LOG"
cache_enter clean pacman > /dev/null
check "pacman: sudo -v first, then paccache keeps one version and drops the uninstalled" "sudo -v|sudo paccache -rk1 -c $work/pkg|paccache -rk1 -c $work/pkg|sudo paccache -ruk0 -c $work/pkg|paccache -ruk0 -c $work/pkg" "$(paste -sd'|' "$SUDO_LOG")"
rm -f "$SUDO_LOG"
SUDO_RC=1 cache_enter clean pacman > /dev/null
rc=$?
check "pacman: a refused password cleans nothing and exits 1" "sudo -v 1" "$(paste -sd' ' "$SUDO_LOG") $rc"

# the page names every cache the script knows, and is registered
page="$repo/configs/quickshell/settings/CachePage.qml"
missing=
for id in $ids; do grep -q "key: \"$id\"" "$page" 2> /dev/null || missing="$missing $id"; done
check "page: every cache the script lists has an entry in CachePage.qml" "" "${missing# }"
check "page: Settings lists it and SettingsWindow shows it" "1 1" "$(grep -c 'name: "Cache"' "$repo/configs/quickshell/settings/Settings.qml") $(grep -c 'CachePage {}' "$repo/configs/quickshell/settings/SettingsWindow.qml")"

exit "$failed"
