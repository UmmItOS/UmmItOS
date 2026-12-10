#!/usr/bin/env bash
# Build the UmmItOS live ISO in Docker. Usage: iso/build.sh [--print-packages | --print-aur]
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo=$(dirname "$here")
# The live session has no login screen and no compiler
skipped='greetd|cage|base-devel'

print_packages() {
    {
        grep -v '^#' "$here/packages.base"
        sed -E 's|^[a-z]+/||' "$repo/install/packages_main" | grep -v '^#' | grep -v -x -E "$skipped"
    } | awk 'NF && !seen[$0]++'
}

print_aur() {
    sed -n 's|^aur/||p' "$repo/install/packages_main"
}

case ${1:-} in
    --print-packages) print_packages; exit ;;
    --print-aur) print_aur; exit ;;
    --inside) ;;
    '') ;;
    *) echo "usage: $0 [--print-packages | --print-aur]" >&2; exit 2 ;;
esac

if [[ ${1:-} != --inside ]]; then
    [[ -n $(ls -A "$repo/configs/quickshell/resources" 2>/dev/null) ]] || { echo "build: configs/quickshell/resources is empty; run: git submodule update --init" >&2; exit 1; }
    mkdir -p "$here/work" "$here/out"
    exec docker run --rm --privileged \
        -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
        -v "$repo:/repo:ro" -v "$here/work:/work" -v "$here/out:/out" \
        archlinux:latest bash /repo/iso/build.sh --inside
fi

# Inside the container, as root.
trap 'chown -R "$HOST_UID:$HOST_GID" /work /out' EXIT
iso=/repo/iso

pacman -Sy --noconfirm reflector
reflector --country Taiwan --protocol https --sort rate --number 5 --save /etc/pacman.d/mirrorlist || true
pacman -Syu --noconfirm archiso reflector base-devel git sudo

id builder &>/dev/null || useradd -m builder
echo 'builder ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/builder

# AUR packages go into a local repo that iso/pacman.conf points at
mkdir -p /work/local-repo /work/aur
chown builder: /work/aur
mapfile -t aur < <(print_aur)

# Resolve dependencies: repo ones go into one pacman run (parallel makepkg -s would fight over the
# pacman lock); ones only the AUR has (python-clickgen for the cursor theme) are built first.
all_aur=("${aur[@]}")
declare -A aur_deps=()
repo_deps=()
for ((i = 0; i < ${#all_aur[@]}; i++)); do
    name=${all_aur[i]}
    rm -rf "/work/aur/${name:?}"
    sudo -u builder git clone --depth 1 "https://aur.archlinux.org/$name.git" "/work/aur/$name"
    aur_deps[$name]=""
    while read -r dep; do
        dep=${dep%%[<>=]*}
        pacman -T "$dep" >/dev/null && continue
        if pacman -Sp "$dep" >/dev/null 2>&1; then
            repo_deps+=("$dep")
        else
            [[ " ${all_aur[*]} " == *" $dep "* ]] || all_aur+=("$dep")
            aur_deps[$name]+=" $dep"
        fi
    done < <(cd "/work/aur/$name" && sudo -u builder makepkg --printsrcinfo |
        sed -nE 's/^[[:space:]]*(make)?depends = ([^ ]+).*/\2/p')
done
((${#repo_deps[@]} == 0)) || pacman -S --needed --noconfirm --asdeps "${repo_deps[@]}"

# Build in rounds: a package waits until the AUR packages it needs are built and installed.
built=" "
pending=("${all_aur[@]}")
failed=()
while ((${#pending[@]})); do
    ready=() waiting=()
    for name in "${pending[@]}"; do
        ok=1
        for dep in ${aur_deps[$name]}; do [[ $built == *" $dep "* ]] || ok=0; done
        if ((ok)); then ready+=("$name"); else waiting+=("$name"); fi
    done
    ((${#ready[@]})) || { echo "build: AUR dependency cycle among: ${waiting[*]}" >&2; exit 1; }
    declare -A pids=()
    for name in "${ready[@]}"; do
        compgen -G "/work/local-repo/$name-[0-9]*.pkg.tar.*" >/dev/null && continue
        sudo -u builder bash -c 'cd "/work/aur/$1" && PKGDEST=/work/local-repo makepkg --noconfirm --nodeps --nocheck --skippgpcheck >"/work/aur/$1.log" 2>&1' _ "$name" &
        pids[$name]=$!
    done
    for name in "${!pids[@]}"; do
        wait "${pids[$name]}" || { failed+=("$name"); tail -n 30 "/work/aur/$name.log" >&2; }
    done
    unset pids
    if ((${#failed[@]})); then
        echo "build: AUR build failed for: ${failed[*]} (logs in iso/work/aur/)" >&2
        exit 1
    fi
    for name in "${ready[@]}"; do
        pacman -U --needed --noconfirm --asdeps /work/local-repo/"$name"-[0-9]*.pkg.tar.*
        built+="$name "
    done
    pending=("${waiting[@]}")
done
rm -f /work/local-repo/ummitos-local.*
repo-add /work/local-repo/ummitos-local.db.tar.gz /work/local-repo/*.pkg.tar.*

# Stage the profile: user files from the repo, then the iso/ overlay on top.
profile=/work/profile
rm -rf "$profile" /work/wd
home=$profile/airootfs/home/ummitos
mkdir -p "$home"
while IFS='|' read -r src dest; do
    [[ -z $src ]] && continue
    if [[ -d /repo/$src ]]; then
        mkdir -p "$home/$dest"
        tar -C "/repo/$src" --exclude=.git -cf - . | tar -C "$home/$dest" -xf -
    else
        mkdir -p "$(dirname "$home/$dest")"
        cp "/repo/$src" "$home/$dest"
    fi
done < "$iso/copy-list"
# The owner's wallpapers are too big for an ISO: the live image gets the one picture drawn for it.
rm -rf "$home/.wallpaper"
mkdir -p "$home/.wallpaper"
cp "$iso/wallpaper/UmmItOS.jpg" "$home/.wallpaper/"
# Oh My Zsh is not installed on the live image
# shellcheck disable=SC2016
sed -i 's|^source \$ZSH/oh-my-zsh.sh|[[ -r $ZSH/oh-my-zsh.sh ]] \&\& &|' "$home/.zshrc"
# shellcheck disable=SC2016
grep -qF '[[ -r $ZSH/oh-my-zsh.sh ]]' "$home/.zshrc" || { echo "build: .zshrc no longer sources oh-my-zsh as expected" >&2; exit 1; }
# oh-my-zsh sets the ls colours; without it ls is plain
printf '%s\n' "alias ls='ls --color=auto'" >> "$home/.zshrc"
tar -C "$iso" --exclude=./work --exclude=./out --exclude=./build.sh --exclude=./README.md \
    --exclude=./packages.base --exclude=./copy-list --exclude=./wallpaper -cf - . | tar -C "$profile" -xf -
print_packages > "$profile/packages.x86_64"
# mkarchiso copies airootfs without file modes, so every executable is listed again.
while IFS= read -r -d '' f; do
    p=${f#"$profile/airootfs"}
    [[ $p == *[\"\$\\]* ]] && { echo "build: cannot list $p in profiledef.sh" >&2; exit 1; }
    printf 'file_permissions+=(["%s"]="1000:1000:755")\n' "$p" >> "$profile/profiledef.sh"
done < <(find "$home" -type f -perm -u+x -print0)
# The profile lives in /work, so mkarchiso sees the repo's iso/ only through this copy.
mkarchiso -v -w /work/wd -o /out "$profile"
ls -la /out
