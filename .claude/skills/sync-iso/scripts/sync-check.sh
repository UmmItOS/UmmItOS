#!/usr/bin/env bash
# Checks a built live ISO against this checkout: the files iso/copy-list and the airootfs overlay put in the
# image, the wallpaper, and every package iso/build.sh asks for. It cannot see the boot files (grub, syslinux,
# efiboot) or a package removed from the list; a rebuild is what brings those in line.
# Usage: sync-check.sh [ISO]   (default: the newest iso/out/*.iso)
set -euo pipefail

repo=$(git rev-parse --show-toplevel)
iso=${1:-}
if [[ -z $iso ]]; then
    iso=$(find "$repo/iso/out" -maxdepth 1 -name '*.iso' -printf '%T@ %p\n' 2>/dev/null | sort -rn | head -1 | cut -d' ' -f2-)
fi
[[ -n $iso && -f $iso ]] || { echo "sync-check: no ISO; build one with iso/build.sh" >&2; exit 2; }

work=$(mktemp -d "$repo/iso/work/sync-check.XXXX")
trap 'chmod -R u+w "$work" 2>/dev/null; rm -rf "$work"' EXIT
echo "sync-check: $iso"

# Only the folders the overlay touches, and the package database, come out of the squashfs.
mapfile -t tops < <(find "$repo/iso/airootfs" -mindepth 1 -maxdepth 1 -printf '%f\n')
xorriso -osirrox on -indev "$iso" -extract /arch/x86_64/airootfs.sfs "$work/airootfs.sfs" >/dev/null 2>&1
unsquashfs -d "$work/root" -f -no-progress "$work/airootfs.sfs" "${tops[@]}" var/lib/pacman/local >/dev/null
root="$work/root"
home="$root/home/ummitos"

ok=0
bad=0
pass() { ok=$((ok + 1)); }
fail() { echo "  $1: $2"; bad=$((bad + 1)); }

check_file() { # repo file, image file, label
    if [[ ! -f $2 ]]; then
        fail "$3" "missing from the image"
    elif cmp -s "$1" "$2"; then
        pass
    else
        fail "$3" "differs from the repo"
    fi
}

# What build.sh does to .zshrc before it ships: the oh-my-zsh guard, then the ls colour alias.
zshrc_expected() {
    # shellcheck disable=SC2016
    sed 's|^source \$ZSH/oh-my-zsh.sh|[[ -r $ZSH/oh-my-zsh.sh ]] \&\& &|' "$1"
    printf '%s\n' "alias ls='ls --color=auto'"
}

# 1. Copy list: folders and files land under the live home, as build.sh copies them.
while IFS='|' read -r src dest; do
    [[ -z $src ]] && continue
    if [[ $src == .wallpaper ]]; then
        # build.sh replaces the wallpaper folder with the one drawn picture
        check_file "$repo/iso/wallpaper/UmmItOS.jpg" "$home/.wallpaper/UmmItOS.jpg" "copy-list $src"
    elif [[ -d $repo/$src ]]; then
        while IFS= read -r -d '' f; do
            rel=${f#"$repo/$src"/}
            check_file "$f" "$home/$dest/$rel" "$src/$rel"
        done < <(find "$repo/$src" -type f -not -name .git -not -path '*/.git/*' -print0)
    elif [[ $src == configs/.zshrc ]]; then
        if cmp -s <(zshrc_expected "$repo/$src") "$home/$dest" 2>/dev/null; then
            pass
        else
            fail "$src" "differs from what build.sh leaves in the image"
        fi
    else
        check_file "$repo/$src" "$home/$dest" "$src"
    fi
done < "$repo/iso/copy-list"

# 2. Overlay: every file in iso/airootfs is copied into the image root as it is. The account files are the
# exception: installing the packages adds the system accounts to them, so each overlay line must only be present.
account_files=' etc/passwd etc/shadow etc/group etc/gshadow '
while IFS= read -r -d '' f; do
    rel=${f#"$repo/iso/airootfs"/}
    if [[ $account_files == *" $rel "* ]]; then
        if [[ ! -f $root/$rel ]]; then
            fail "airootfs/$rel" "missing from the image"
        elif [[ -z $(grep -vxFf "$root/$rel" "$f" || true) ]]; then
            pass
        else
            fail "airootfs/$rel" "lines missing from the image"
        fi
    else
        check_file "$f" "$root/$rel" "airootfs/$rel"
    fi
done < <(find "$repo/iso/airootfs" -type f -print0)

# 3. Packages: every name build.sh lists, official and AUR, is in the image's pacman database.
installed="$work/installed"
awk '/^%NAME%$/{getline; print}' "$root"/var/lib/pacman/local/*/desc | sort -u > "$installed"
while read -r pkg; do
    [[ -z $pkg ]] && continue
    if grep -qx -- "$pkg" "$installed"; then
        pass
    else
        fail "package $pkg" "not installed in the image"
    fi
done < <("$repo/iso/build.sh" --print-packages)

echo "sync-check: $ok matched, $bad problem(s)"
((bad == 0))
