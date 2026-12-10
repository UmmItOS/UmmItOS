#!/usr/bin/env bash
# shellcheck disable=SC2015,SC2016 # ok/fail chains never fail in ok(); the sed patterns are literal
# check-iso.sh: the live ISO profile holds no installer, has every package and AUR build, and copies what copy-config.sh copies.
# Static: no Docker, no ISO. Usage: check-iso.sh [repo root]   (exit 0 = all hold)

root=$(cd "${1:-$(dirname "$0")/../../../..}" && pwd)
iso=$root/iso
failed=0

fail() { echo "FAIL $*"; failed=1; }
ok() { echo "ok   $*"; }

[[ -x $iso/build.sh ]] || { echo "FAIL $iso/build.sh missing"; exit 1; }
generated=$("$iso/build.sh" --print-packages) || { echo "FAIL build.sh --print-packages"; exit 1; }
aur_built=$("$iso/build.sh" --print-aur) || { echo "FAIL build.sh --print-aur"; exit 1; }

# 1. No way to install
bad=$({ printf '%s\n' "$generated"; cat "$iso/packages.base"; } | grep -x -E 'archinstall|arch-install-scripts' | sort -u | tr '\n' ' ' || true)
[[ -z $bad ]] && ok "no archinstall or arch-install-scripts in the package lists" || fail "installer package in a list: $bad"

# 2. Every official package of packages_main is there (greetd, cage, base-devel are left out on purpose)
missing=""
while read -r pkg; do
	[[ $pkg == "" || $pkg == "#"* || $pkg == aur/* ]] && continue
	pkg=${pkg#*/}
	[[ $pkg =~ ^(greetd|cage|base-devel)$ ]] && continue
	grep -qx "$pkg" <<< "$generated" || missing+=" $pkg"
done < "$root/install/packages_main"
[[ -z $missing ]] && ok "every official package of packages_main is in the generated list" || fail "missing from the generated list:$missing"

# 3. Every AUR package has a build entry and is installed from the local repo
missing=""
while read -r pkg; do
	[[ $pkg == aur/* ]] || continue
	pkg=${pkg#aur/}
	grep -qx "$pkg" <<< "$aur_built" || missing+=" $pkg(no build entry)"
	grep -qx "$pkg" <<< "$generated" || missing+=" $pkg(not in the list)"
done < "$root/install/packages_main"
[[ -z $missing ]] && ok "every aur/ package is built and listed" || fail "AUR:$missing"
grep -q '^\[ummitos-local\]' "$iso/pacman.conf" && grep -q 'file:///' "$iso/pacman.conf" \
	&& ok "pacman.conf points at the local repo" || fail "pacman.conf has no [ummitos-local] file:// repo"

# 4. Autologin and the desktop start
grep -q -- '--autologin ummitos' "$iso"/airootfs/etc/systemd/system/getty*/autologin.conf 2>/dev/null \
	&& ok "autologin override" || fail "autologin override missing or wrong"
grep -q 'Hyprland' "$iso/airootfs/home/ummitos/.zprofile" 2>/dev/null \
	&& ok ".zprofile starts Hyprland" || fail ".zprofile missing or does not start Hyprland"
grep -q 'iso_label="UMMITOS_LIVE"' "$iso/profiledef.sh" && ok "ISO label" || fail "profiledef.sh label is not UMMITOS_LIVE"

# 5. The copy list is the one copy-config.sh has
want=$(sed -nE 's/^ *"\$PARENT_DIR\/([^|]*)\|([^|]*)\|.*/\1|\2/p' "$root/install/copy-config.sh" \
	| sed -E 's/\|\$config_dir\//|.config\//; s/\|\$HOME\//|/')
have=$(grep -v '^$' "$iso/copy-list")
if [[ -n $want && $want == "$have" ]]; then
	ok "copy-list equals the copy steps of install/copy-config.sh"
else
	fail "copy-list differs from install/copy-config.sh:"
	diff <(echo "$want") <(echo "$have")
fi

# 6. None of the installer is shipped
found=$(find "$iso" \( -path "$iso/work" -o -path "$iso/out" \) -prune -o \( -name install-menu.sh -o -name setup.sh -o -name install -type d \) -print)
[[ -z $found ]] && ok "iso/ has no install-menu.sh, setup.sh or install/" || fail "installer files in iso/: $found"

# 7. The health check has nothing to compare in a live session, and the image carries the mark that says so
empty=$(mktemp -d)
live_out=$(HOME=$empty UMMITOS_LIVE_MARK="$iso/airootfs/etc/ummitos-live" "$root/script/misc/doctor.sh" 2>&1 | tail -n1)
none_out=$(HOME=$empty UMMITOS_LIVE_MARK="$empty/no-such-mark" "$root/script/misc/doctor.sh" 2>&1 | tail -n1)
rm -rf "$empty"
[[ $live_out == $'done\t1\t0\t0' ]] && ok "health check passes in a live session" || fail "health check in a live session printed: $live_out"
[[ $none_out == $'done\t0\t0\t1' ]] && ok "health check still fails without the mark and without a repo" || fail "health check without a mark printed: $none_out"

exit $failed
