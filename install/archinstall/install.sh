#!/usr/bin/env bash

set -euo pipefail

base=${UMMITOS_BASE:-https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/install/archinstall}
choice=${UMMITOS_CHOICE:-}
read -ra extra <<< "${UMMITOS_ARCHINSTALL_ARGS:-}"

if [[ -z $choice ]]; then
	printf '%s\n' 'How should the disk be set up?' \
		'  1) Standard: asks the disk, username and password once, then installs unattended (no encryption; pick 2 for full encryption)' \
		'  2) Full encryption: everything including /boot, unlocked at the GRUB prompt (UEFI only, wipes the disk you pick)'
	read -rp 'Choose 1 or 2: ' answer < /dev/tty
	case $answer in
		1) choice=standard ;;
		2) choice=full ;;
		*) echo 'Please run it again and answer 1 or 2.' >&2; exit 1 ;;
	esac
fi

case $choice in
	standard)
		command -v python3 >/dev/null || { echo 'install: python3 is required but not found' >&2; exit 1; }
		gen=$(mktemp)
		curl -fsSL "$base/gen-standard-config.py" -o "$gen"
		printf '%s  %s\n' '588e066c44b913fe97bf18a0c2c9525230cc1a833c0f61ed735f36632ddef9d5' "$gen" | sha256sum -c -
		tmpl=$(mktemp)
		curl -fsSL "$base/config.json" -o "$tmpl"
		out=$(mktemp -d)
		python3 "$gen" "$tmpl" "$out"
		exec archinstall --silent --config "$out/config.json" --creds "$out/creds.json" "${extra[@]}"
		;;
	full) ;;
	*) echo "install: unknown choice $choice" >&2; exit 1 ;;
esac

disk=${UMMITOS_DISK:-}
if [[ -z $disk ]]; then
	lsblk -dpno NAME,SIZE,MODEL | grep -v -E '^/dev/(loop|sr|zram)'
	read -rp 'Disk to wipe and encrypt (for example /dev/sda): ' disk < /dev/tty
fi
[[ -b $disk ]] || { echo "install: $disk is not a disk" >&2; exit 1; }
if [[ -z ${UMMITOS_YES:-} ]]; then
	read -rp "Everything on $disk will be erased. Type the disk name again to go on: " again < /dev/tty
	[[ $again == "$disk" ]] || { echo 'Names differ, nothing was changed.' >&2; exit 1; }
fi

luks_disk=$(mktemp)
curl -fsSL "$base/luks-disk.sh" -o "$luks_disk"
printf '%s  %s\n' '295df0df20872152f12769ee8b9de374716abd0973beab8e5e498b7b3bd8ca73' "$luks_disk" | sha256sum -c -
bash "$luks_disk" "$disk"
tmpl=$(mktemp)
curl -fsSL "$base/config-luks.json" -o "$tmpl"
sed -i "s|https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/install/archinstall/|$base/|g" "$tmpl"
archinstall --skip-boot --config "$tmpl" "${extra[@]}"
