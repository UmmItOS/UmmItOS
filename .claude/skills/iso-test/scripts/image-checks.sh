#!/usr/bin/env bash
# Checks the contents of a built live ISO against what iso/README.md promises: what is left out, what is in,
# who can log in, and that nothing personal from the repo is in it. Prints one PASS or FAIL line per check.
# Usage: image-checks.sh <repo> <iso>   (exit 1 on any FAIL)
set -uo pipefail

repo=$1
iso=$2
mkdir -p "$repo/iso/work"
work=$(mktemp -d "$repo/iso/work/iso-test-image.XXXX")
trap 'chmod -R u+w "$work" 2>/dev/null; rm -rf "$work"' EXIT

pass=0
fail=0
ok() { echo "PASS $1"; pass=$((pass + 1)); }
bad() { echo "FAIL $1: $2"; fail=$((fail + 1)); }

xorriso -osirrox on -indev "$iso" -extract /arch/x86_64/airootfs.sfs "$work/airootfs.sfs" >/dev/null 2>&1 || { bad "image readable" "cannot extract airootfs.sfs"; echo "image: $pass passed, $((fail + 1)) failed"; exit 1; }
unsquashfs -l "$work/airootfs.sfs" | sed -e 's|^squashfs-root||' -e 's| -> .*||' > "$work/listing"
unsquashfs -d "$work/root" -f -no-progress "$work/airootfs.sfs" home etc root var/lib/pacman/local >/dev/null 2>&1
root="$work/root"
live=ummitos
home="$root/home/$live"

# An empty or failed package list would make every package check pass, so it is a failure of its own.
if ! packages=$("$repo/iso/build.sh" --print-packages) || [[ -z $packages ]]; then
    bad "package list is generated" "build.sh --print-packages failed or printed nothing"
    echo "image: $pass passed, $fail failed"
    exit 1
fi
printf '%s\n' "$packages" > "$work/packages"
# What the image really has installed, from its pacman database (dependencies included), not from the list
awk '/^%NAME%$/{getline; print}' "$root"/var/lib/pacman/local/*/desc 2>/dev/null | sort -u > "$work/installed"
installed_count=$(wc -l < "$work/installed")
if ((installed_count > 100)); then ok "pacman database holds $installed_count packages"; else bad "pacman database holds packages" "only $installed_count"; fi

# 1. The installer is not in the live system
if grep -E '/(archinstall|pacstrap|genfstab|arch-chroot)$|/install-menu\.sh$|/setup\.sh$|/post-install\.sh$' "$work/listing" > "$work/hits"; then
    bad "no installer programs or scripts" "$(head -3 "$work/hits" | tr '\n' ' ')"
else
    ok "no installer programs or scripts"
fi
if grep -E '/ummitos/(install|lib)(/|$)|^/(install|lib)/' "$work/listing" >/dev/null; then
    bad "no install/ or lib/ in the image root or the live home" "found in the listing"
else
    ok "no install/ or lib/ in the image root or the live home"
fi

# 2. Packages iso/README.md leaves out, and packages it promises. Checked in the image's pacman database, so a
# dependency pulled in by a listed package is caught as well as a listed one.
for pkg in archinstall arch-install-scripts greetd cage base-devel sudo openssh speech-dispatcher espeak-ng grub efibootmgr refind clonezilla fsarchiver partclone partimage; do
    if grep -qx -- "$pkg" "$work/installed"; then bad "left out: $pkg" "installed in the image"; else ok "left out: $pkg"; fi
done
# SF Pro is Apple's font: the installer downloads it, and the image must not carry it (iso/README.md)
if grep -iE '/SF-(Pro|Mono|Compact)' "$work/listing" > "$work/hits"; then
    bad "no Apple SF font in the image" "$(head -3 "$work/hits" | tr '\n' ' ')"
else
    ok "no Apple SF font in the image"
fi
if grep -q '^nvidia' "$work/installed"; then bad "no NVIDIA drivers" "$(grep '^nvidia' "$work/installed" | head -2 | tr '\n' ' ')"; else ok "no NVIDIA drivers"; fi
for pkg in mesa vulkan-radeon vulkan-intel; do
    if grep -qx -- "$pkg" "$work/installed"; then ok "GPU package: $pkg"; else bad "GPU package: $pkg" "not installed in the image"; fi
done

# The volatile journal: changes are lost at shutdown, so the journal lives in RAM
if grep -q '^Storage=volatile' "$root/etc/systemd/journald.conf.d/volatile-storage.conf" 2>/dev/null; then
    ok "journal is volatile (changes lost at shutdown)"
else
    bad "journal is volatile" "Storage=volatile is not in the journald drop-in"
fi

# 3. Users and logins: ummitos logs in on tty1 with no prompt and password ummitos; root cannot log in
if grep -q '^ummitos:x:1000:' "$root/etc/passwd"; then ok "user ummitos is uid 1000"; else bad "user ummitos is uid 1000" "not in /etc/passwd"; fi
if grep -q '^root:!\*' "$root/etc/shadow"; then ok "root password is locked"; else bad "root password is locked" "root's shadow field is not locked"; fi
stored=$(awk -F: '$1=="ummitos"{print $2}' "$root/etc/shadow")
salt=$(cut -d'$' -f3 <<< "$stored")
if [[ -n $salt && $(openssl passwd -6 -salt "$salt" ummitos) == "$stored" ]]; then
    ok "ummitos password is ummitos"
else
    bad "ummitos password is ummitos" "the stored hash does not match"
fi
# the unit is a systemd template (getty@tty1); a glob keeps the literal "@" out of the file
autologin=$(find "$root/etc/systemd/system" -path '*getty*tty1.service.d/autologin.conf' -print -quit 2>/dev/null)
if [[ -n $autologin ]] && grep -qE '^ExecStart=.*[[:space:]]--autologin[[:space:]]+ummitos([[:space:]]|$)' "$autologin"; then
    ok "tty1 logs ummitos in without a prompt"
else
    bad "tty1 logs ummitos in without a prompt" "autologin override is missing or wrong"
fi
if [[ -f $home/.local/state/ummitos/first-run-done ]]; then ok "first-run marker is set"; else bad "first-run marker is set" "marker missing; the first run would start"; fi

# 4. What the live home holds
mapfile -t wall < <(find "$home/.wallpaper" -mindepth 1 -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort)
mapfile -t want < <(find "$repo/iso/wallpaper" -mindepth 1 -maxdepth 1 -type f -printf '%f\n' 2>/dev/null | sort)
if ((${#want[@]} > 0)) && [[ ${wall[*]} == "${want[*]}" ]]; then
    ok "wallpaper holds the ${#want[@]} shipped pictures"
else
    bad "wallpaper holds the shipped pictures" "${#wall[@]} in ~/.wallpaper, ${#want[@]} in iso/wallpaper"
fi
size=$(du -sm "$home/.wallpaper" 2>/dev/null | cut -f1)
if [[ -n $size ]] && ((size < 20)); then ok "wallpaper folder under 20 MB (${size} MB)"; else bad "wallpaper folder under 20 MB" "${size:-?} MB"; fi

# 4b. File modes and owners as profiledef.sh sets them (the squashfs keeps them): the shadow file is readable
# by root only, /root is closed to others, and the live home belongs to ummitos.
unsquashfs -lln "$work/airootfs.sfs" > "$work/modes" 2>/dev/null
mode_of() { awk -v p="squashfs-root/$1" '$NF == p { print $1, $2 }' "$work/modes" | head -1; }
check_mode() { # path, expected "mode owner"
    local got
    got=$(mode_of "$1")
    if [[ $got == "$2" ]]; then ok "mode of /$1 is $2"; else bad "mode of /$1 is $2" "it is '${got:-missing}'"; fi
}
check_mode etc/shadow "-r-------- 0/0"
check_mode root "drwxr-x--- 0/0"
check_mode home/ummitos "drwxr-x--- 1000/1000"

# The quickshell resources (brand images) are copied into the live home and none of them is empty.
res="$home/.config/quickshell/ummitos/resources"
if [[ -d $res ]] && (($(find "$res" -type f | wc -l) > 0)) && (($(find "$res" -type f -empty | wc -l) == 0)); then
    ok "quickshell resources are in the live home and not empty"
else
    bad "quickshell resources are in the live home and not empty" "missing, empty, or no files"
fi

# 5. Personal data: only what the repo copies into the live home, and the overlay, is checked.
# Package defaults in /etc (makepkg.conf, lynx.cfg) hold example paths, so /etc is not scanned for them.
email=$(git -C "$repo" config user.email || true)
hits=$(grep -rIlP '/home/(?!ummitos(/|:|$))[A-Za-z]' "$home" "$root/etc/ummitos-live" 2>/dev/null | wc -l)
if ((hits == 0)); then ok "no other user's home path in the live home"; else bad "no other user's home path in the live home" "$hits file(s)"; fi
# An unset address must not turn this check into a silent pass.
if [[ -z $email ]]; then
    bad "git author address is set, so it can be searched for" "git config user.email is empty"
else
    hits=$(grep -rIlF -- "$email" "$root" 2>/dev/null | wc -l)
    if ((hits == 0)); then ok "the git author address is not in the image"; else bad "the git author address is not in the image" "$hits file(s)"; fi
fi
hits=$(find "$home" -name .git -o -name '*.orig' -o -name '*.rej' -o -name '*.log' -o -name '__pycache__' | wc -l)
if ((hits == 0)); then ok "no version-control folders or build leftovers in the live home"; else bad "no version-control folders or build leftovers" "$hits path(s)"; fi
hits=$(find "$home" -name 'id_rsa*' -o -name 'id_ed25519*' -o -name '*.pem' -o -name '*.key' -o -name '.env' | wc -l)
if ((hits == 0)); then ok "no key or env files in the live home"; else bad "no key or env files in the live home" "$hits path(s)"; fi
hits=$(grep -rIl 'PRIVATE KEY' "$home" 2>/dev/null | wc -l)
if ((hits == 0)); then ok "no private key material in the live home"; else bad "no private key material in the live home" "$hits file(s)"; fi

# 6. The boot media: BIOS and UEFI entries, and the volume label the profile sets
el_torito=$(xorriso -indev "$iso" -report_el_torito plain 2>/dev/null || true)
if grep -q 'BIOS' <<< "$el_torito"; then ok "El Torito BIOS entry"; else bad "El Torito BIOS entry" "not found"; fi
if grep -q 'UEFI' <<< "$el_torito"; then ok "El Torito UEFI entry"; else bad "El Torito UEFI entry" "not found"; fi
label=$(blkid -p -o value -s LABEL "$iso")
if [[ $label == UMMITOS_LIVE ]]; then ok "volume label UMMITOS_LIVE"; else bad "volume label UMMITOS_LIVE" "label is '$label'"; fi

echo "image: $pass passed, $fail failed"
((fail == 0))
