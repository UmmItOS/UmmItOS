#!/usr/bin/env bash

set -u

cmd=${1:-}
repo=${2:-}

[[ -d $repo/.git ]] || { echo "release: ${repo:-no folder given} is not a clone" >&2; exit 2; }

newest() {
	git -C "$repo" tag --list 'v*' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -n1
}

case $cmd in
	latest)
		[[ ${3:-} == --fetch ]] && { timeout 15 git -C "$repo" fetch --quiet --tags 2> /dev/null || true; }
		newest
		;;
	update)
		timeout 60 git -C "$repo" fetch --quiet --tags || exit 1
		tag=$(newest)
		[[ -n $tag ]] || { echo "release: no release tag found" >&2; exit 1; }
		git -C "$repo" checkout --quiet "$tag" || exit 1
		git -C "$repo" submodule update --init --recursive --quiet || exit 1
		;;
	*)
		echo "usage: release.sh latest|update REPO" >&2
		exit 2
		;;
esac
