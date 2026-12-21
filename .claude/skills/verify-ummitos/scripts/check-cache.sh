#!/usr/bin/env bash
# shellcheck disable=SC2016

# script/misc/cache.sh on a scratch HOME with stub sudo, docker and notify-send: never the real caches.

repo=$(cd "$(dirname "$0")/../../../.." && pwd)
work=$(mktemp -d) || exit 2
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/fakehome/.cache" "$work/pkg"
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
cache() { HOME="$work/fakehome" XDG_CACHE_HOME="$work/fakehome/.cache" PATH="$work/bin:$PATH" "$script" "$@" < /dev/null 2>&1; }
cache_enter() { printf '\n' | HOME="$work/fakehome" XDG_CACHE_HOME="$work/fakehome/.cache" PATH="$work/bin:$PATH" "$script" "$@" 2>&1; }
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

fill "$work/fakehome/.cache/paru"
fill "$work/fakehome/.cache/go-build"
fill "$work/fakehome/.npm/_cacache"
mkdir -p "$work/fakehome/.cache/yarn"
check "scan: lists the folders that hold something, not an empty one" "paru npm go" "$(listed | tr ' ' '\n' | grep -E '^(paru|npm|go|yarn)$' | paste -sd' ')"
check "scan: a size and no sudo for a folder in the home" "paru 1 0" "$(cache scan | awk -F'\t' '$1=="paru" {print $1, ($2 >= 8000), $3}')"

# docker: Images and Build Cache reclaimable count, Local Volumes never (the two columns the script asks for); unused networks are `network ls` minus the ones `ps -a` names; any other command is logged
stub docker 'case $1 in
system) printf "Images|%s\nContainers|0B\nLocal Volumes|316.3MB (100%%)\nBuild Cache|%s\n" "${DOCKER_IMAGES:-0B}" "${DOCKER_CACHE:-0B}" ;;
network) if [[ $2 == ls ]]; then printf "%s" "${DOCKER_NETS:-}"; else echo docker "$@" >> "$DOCKER_LOG"; fi ;;
ps) printf "%s" "${DOCKER_USED:-}" ;;
*) echo docker "$@" >> "$DOCKER_LOG" ;;
esac'
export DOCKER_LOG="$work/docker.log"
check "scan: docker counts reclaimable images and build cache, not volumes" "2860360000" "$(DOCKER_IMAGES="2.827GB (99%)" DOCKER_CACHE=33.36MB cache scan | awk -F'\t' '$1=="docker" {print $2}')"
check "scan: no docker row when nothing is reclaimable and no network is unused" "" "$(cache scan | awk -F'\t' '$1=="docker"')"
check "scan: unused networks alone make a docker row of size 0, no sudo" "$(printf 'docker\t0\t0')" "$(DOCKER_NETS=$'a\nb\n' cache scan | awk -F'\t' '$1=="docker"')"
check "scan: networks that stopped containers are set to use are not unused, so no row" "" "$(DOCKER_NETS=$'a\nb\n' DOCKER_USED=$'a,b\n' cache scan | awk -F'\t' '$1=="docker"')"

# clean: build cache, images, then the unused networks; a dry run runs none of them
rm -f "$DOCKER_LOG"
DOCKER_NETS=$'a\nb\nc\n' DOCKER_USED=$'b\nx,c\n' cache_enter clean docker > /dev/null
check "docker: clean prunes the build cache and the images, then removes only the unused networks" "docker builder prune -af|docker image prune -af|docker network rm a" "$(paste -sd'|' "$DOCKER_LOG")"
rm -f "$DOCKER_LOG"
out=$(DOCKER_NETS=$'a\n' UMMITOS_DRY_RUN=1 cache clean docker)
check "docker dry run: names the network removal and runs nothing" "would run: docker network rm a clean" "$(grep 'network rm' <<< "$out") $([[ -e $DOCKER_LOG ]] && echo logged || echo clean)"
stub docker 'exit 1'
check "scan: no docker row when the daemon cannot be reached" "" "$(cache scan | awk -F'\t' '$1=="docker"')"

# dry run: nothing is removed, nothing is asked
out=$(UMMITOS_DRY_RUN=1 cache clean paru go)
check "dry run: prints what it would run" "would run: find $work/fakehome/.cache/paru -mindepth 1 -delete" "$(grep 'paru' <<< "$out" | grep 'would run')"
check "dry run: removes nothing" "yes yes" "$([[ -f $work/fakehome/.cache/paru/a/b/file ]] && echo yes) $([[ -f $work/fakehome/.cache/go-build/top ]] && echo yes)"

# an unknown id stops before anything is removed
mkdir -p "$work/fakehome/.cache/other" && echo keep > "$work/fakehome/.cache/other/file"
cache clean paru nope > /dev/null
check "clean: an unknown id is refused (exit 2)" 2 "$?"
check "clean: ... and nothing was removed before it" yes "$([[ -f $work/fakehome/.cache/paru/a/b/file ]] && echo yes)"
cache clean > /dev/null
check "clean: no id is refused (exit 2)" 2 "$?"

# the real clean, on the scratch home
cache_enter clean paru go > /dev/null
check "clean: the chosen folders are empty, read-only files included" "0 0" "$(find "$work/fakehome/.cache/paru" -mindepth 1 | wc -l) $(find "$work/fakehome/.cache/go-build" -mindepth 1 | wc -l)"
check "clean: the folders themselves stay" "yes yes" "$([[ -d $work/fakehome/.cache/paru ]] && echo yes) $([[ -d $work/fakehome/.cache/go-build ]] && echo yes)"
check "clean: a cache that was not chosen is untouched" yes "$([[ -f $work/fakehome/.npm/_cacache/a/b/file ]] && echo yes)"
check "clean: a folder that is no cache is untouched" keep "$(cat "$work/fakehome/.cache/other/file")"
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
