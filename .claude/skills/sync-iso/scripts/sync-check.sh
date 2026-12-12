#!/usr/bin/env bash
# Checks a built live ISO against this checkout: the files and links iso/copy-list and the airootfs overlay put in
# the image, the wallpaper, that the image holds no extra file in those folders, that no git-ignored file is shipped,
# and that every package iso/build.sh asks for is installed. It cannot see the boot files (grub, syslinux, efiboot)
# or a package removed from the list; a rebuild is what brings those in line.
# Usage: sync-check.sh [ISO]   (default: the newest iso/out/*.iso)
set -euo pipefail

repo=$(git rev-parse --show-toplevel)
iso=${1:-}
if [[ -z $iso ]]; then
    iso=$(find "$repo/iso/out" -maxdepth 1 -name '*.iso' -printf '%T@ %p\n' 2>/dev/null | sort -rn | head -1 | cut -d' ' -f2-)
fi
[[ -n $iso && -f $iso ]] || { echo "sync-check: no ISO; build one with iso/build.sh" >&2; exit 2; }

mkdir -p "$repo/iso/work"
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

check_file() { # repo path, image path, label; a link is compared by its target, a file by its bytes
    if [[ -L $1 ]]; then
        if [[ -L $2 && $(readlink "$1") == "$(readlink "$2")" ]]; then pass; else fail "$3" "link differs from the repo or is missing"; fi
    elif [[ -L $2 || ! -f $2 ]]; then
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
        # files and links that build.sh would copy: everything except git's own folder and files
        repo_list="$work/repo-list"
        find "$repo/$src" \( -type f -o -type l \) -not -name .git -not -path '*/.git/*' -printf '%P\n' | sort > "$repo_list"
        while IFS= read -r rel; do
            check_file "$repo/$src/$rel" "$home/$dest/$rel" "$src/$rel"
        done < "$repo_list"
        # the image must not hold anything this folder does not have
        if [[ -d $home/$dest ]]; then
            find "$home/$dest" \( -type f -o -type l \) -printf '%P\n' | sort > "$work/image-list"
        else
            : > "$work/image-list"
        fi
        while IFS= read -r extra; do
            fail "$dest/$extra" "in the image but not in $src"
        done < <(comm -13 "$repo_list" "$work/image-list")
        # build.sh copies git-ignored files too (tar excludes only .git), so one of them would ship
        ignored=$(git -C "$repo" ls-files --others --ignored --exclude-standard -- "$src" | head -3 | tr '\n' ' ')
        if [[ -n $ignored ]]; then fail "$src" "git-ignored files would be shipped: $ignored"; else pass; fi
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

# 2. Overlay: every file or link in iso/airootfs is copied into the image root as it is. The account files are the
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
done < <(find "$repo/iso/airootfs" \( -type f -o -type l \) -print0)

# 3. Packages: every name build.sh lists, official and AUR, is in the image's pacman database. An empty or failed
# list would pass every name, so it is a failure of its own.
installed="$work/installed"
awk '/^%NAME%$/{getline; print}' "$root"/var/lib/pacman/local/*/desc | sort -u > "$installed"
if ! packages=$("$repo/iso/build.sh" --print-packages) || [[ -z $packages ]]; then
    fail "package list" "build.sh --print-packages failed or printed nothing"
else
    while read -r pkg; do
        [[ -z $pkg ]] && continue
        if grep -qx -- "$pkg" "$installed"; then
            pass
        else
            fail "package $pkg" "not installed in the image"
        fi
    done <<< "$packages"
fi

echo "sync-check: $ok matched, $bad problem(s)"
((bad == 0))
