#!/usr/bin/env bash
# Copies the shell in this checkout (configs/quickshell) into the running copy, backs the copy up first, and restarts the shell.
# Usage: sync-config.sh [--check]    --check lists what differs and changes nothing.
set -euo pipefail

repo=$(cd "${BASH_SOURCE[0]%/*}/../../../.." && pwd)
src=$repo/configs/quickshell
dest=${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/ummitos
backups=${XDG_STATE_HOME:-$HOME/.local/state}/ummitos/sync-backup

if [[ ! -d $dest ]]; then
	echo "No shell at $dest: nothing to sync." >&2
	exit 1
fi
if [[ $(readlink -f "$dest") == "$(readlink -f "$src")" ]]; then
	echo "$dest is this checkout (a link): edits already reach it. Nothing to sync."
	exit 0
fi

echo "From: $src ($(git -C "$repo" branch --show-current), $(git -C "$repo" status --short | wc -l) uncommitted files)"
echo "To:   $dest"

changed=()
while IFS= read -r -d '' f; do
	rel=${f#"$src"/}
	cmp -s "$f" "$dest/$rel" || changed+=("$rel")
done < <(find "$src" \( -type f -o -type l \) -not -path '*/.git*' -print0)

if ((${#changed[@]} == 0)); then
	echo "Already in sync."
	exit 0
fi
printf '  %s\n' "${changed[@]}"
echo "${#changed[@]} file(s) differ."
[[ ${1:-} == --check ]] && exit 0

mkdir -p "$backups"
backup=$backups/$(date +%Y%m%d-%H%M%S).tar.gz
tar -C "${dest%/*}" -czf "$backup" "${dest##*/}"
echo "Backup: $backup (restore: tar -C ${dest%/*} -xzf <it>)"

for rel in "${changed[@]}"; do
	mkdir -p "$dest/${rel%/*}"
	cp -a "$src/$rel" "$dest/$rel"
done

"$HOME/script/misc/restart-shell.sh"
qs log -c ummitos 2> /dev/null | grep -E 'ERROR|Configuration Loaded' | tail -n 3
