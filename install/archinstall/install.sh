#!/usr/bin/env bash
# UmmItOS installer front door, run from the Arch ISO: asks how to encrypt the disk, then runs archinstall.
# usage: bash <(curl -fsSL <raw url of this file>)
# Tests skip the questions with UMMITOS_CHOICE=standard|full, UMMITOS_DISK, UMMITOS_YES=1 and add archinstall flags with UMMITOS_ARCHINSTALL_ARGS.
# Style: https://style.ysap.sh/

set -euo pipefail

base=${UMMITOS_BASE:-https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/install/archinstall}
choice=${UMMITOS_CHOICE:-}
read -ra extra <<< "${UMMITOS_ARCHINSTALL_ARGS:-}"

if [[ -z $choice ]]; then
	printf '%s\n' 'How should the disk be set up?' \
		'  1) Standard: archinstall asks for everything (you can encrypt the root partition there, /boot stays readable)' \
		'  2) Full encryption: everything including /boot, unlocked at the GRUB prompt (UEFI only, wipes the disk you pick)'
	read -rp 'Choose 1 or 2: ' answer < /dev/tty
	case $answer in
		1) choice=standard ;;
		2) choice=full ;;
		*) echo 'Please run it again and answer 1 or 2.' >&2; exit 1 ;;
	esac
fi

case $choice in
	standard) exec archinstall --config-url "$base/config.json" "${extra[@]}" ;;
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

bash <(curl -fsSL "$base/luks-disk.sh") "$disk"
archinstall --skip-boot --config-url "$base/config-luks.json" "${extra[@]}"
