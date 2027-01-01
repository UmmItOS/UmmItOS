#!/usr/bin/env bash

set -euo pipefail

base=${UMMITOS_BASE:-https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/install/archinstall}
pkgbase=${base%/archinstall}
choice=${UMMITOS_CHOICE:-}
read -ra extra <<< "${UMMITOS_ARCHINSTALL_ARGS:-}"

run_archinstall() {
	while ! archinstall "$@"; do
		read -rp 'Install failed (often a mirror download). Run reflector and retry? [y/N] ' answer < /dev/tty || exit 1
		case $answer in
			y|Y) reflector --protocol https --sort rate --latest 20 --save /etc/pacman.d/mirrorlist || true ;;
			*) exit 1 ;;
		esac
	done
	python3 "$gen" --copy-wifi || echo 'install: warning: could not copy live Wi-Fi settings; configure Wi-Fi after boot' >&2
}

if [[ -z $choice ]]; then
	printf '%s\n' 'How should the disk be set up?' \
		'  1) Standard: asks the disk, username and password once, then installs unattended (no encryption; pick 2 for full encryption)' \
		'  2) Full encryption: asks the disk, username and password once, then installs without further questions (the LUKS unlock time and passphrase are asked too; UEFI only, wipes the disk you pick)'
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
		printf '%s  %s\n' '794f6ba3a9f1a6cdb8c6106184b27cf033ab0fff1dce0fa6595c331b17682b2f' "$gen" | sha256sum -c -
		tmpl=$(mktemp)
		curl -fsSL "$base/config.json" -o "$tmpl"
		main=$(mktemp)
		curl -fsSL "$pkgbase/packages_main" -o "$main"
		gpu=$(mktemp)
		curl -fsSL "$pkgbase/packages_gpu" -o "$gpu"
		laptop=$(mktemp)
		curl -fsSL "$pkgbase/packages_laptop" -o "$laptop"
		out=$(mktemp -d)
		python3 "$gen" "$tmpl" "$out" "$main" "$gpu" "$laptop"
		run_archinstall --silent --config "$out/config.json" --creds "$out/creds.json" "${extra[@]}"
		exit 0
		;;
	full) ;;
	*) echo "install: unknown choice $choice" >&2; exit 1 ;;
esac

disk=${UMMITOS_DISK:-}
echo "==> [1/5] Select target disk to wipe and encrypt (GPT + EFI + LUKS2)"
if [[ -z $disk ]]; then
	lsblk -dpno NAME,SIZE,MODEL | grep -v -E '^/dev/(loop|sr|zram)'
	read -rp 'Disk to wipe and encrypt (for example /dev/sda): ' disk < /dev/tty
fi
[[ -b $disk ]] || { echo "install: $disk is not a disk" >&2; exit 1; }
echo "==> [2/5] Confirm wiping $disk (all existing data will be erased)"
if [[ -z ${UMMITOS_YES:-} ]]; then
	read -rp "Everything on $disk will be erased. Type the disk name again to go on: " again < /dev/tty
	[[ $again == "$disk" ]] || { echo 'Names differ, nothing was changed.' >&2; exit 1; }
fi

luks_disk=$(mktemp)
curl -fsSL "$base/luks-disk.sh" -o "$luks_disk"
printf '%s  %s\n' '24e0f1faa68c08e0651098d2828fa1b9a0bcf1f05cf58fb76ab5ee0cfa1c354d' "$luks_disk" | sha256sum -c -
bash "$luks_disk" "$disk"
command -v python3 >/dev/null || { echo 'install: python3 is required but not found' >&2; exit 1; }
gen=$(mktemp)
curl -fsSL "$base/gen-standard-config.py" -o "$gen"
printf '%s  %s\n' '794f6ba3a9f1a6cdb8c6106184b27cf033ab0fff1dce0fa6595c331b17682b2f' "$gen" | sha256sum -c -
tmpl=$(mktemp)
curl -fsSL "$base/config-luks.json" -o "$tmpl"
sed -i "s|https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/install/archinstall/|$base/|g" "$tmpl"
main=$(mktemp)
curl -fsSL "$pkgbase/packages_main" -o "$main"
gpu=$(mktemp)
curl -fsSL "$pkgbase/packages_gpu" -o "$gpu"
laptop=$(mktemp)
curl -fsSL "$pkgbase/packages_laptop" -o "$laptop"
out=$(mktemp -d)
echo "==> [5/5] Set system username and password (used for login and root)"
UMMITOS_DISK=$disk python3 "$gen" "$tmpl" "$out" "$main" "$gpu" "$laptop"
echo "==> Running archinstall unattended (base system, packages, and LUKS GRUB setup)..."
run_archinstall --silent --skip-boot --config "$out/config.json" --creds "$out/creds.json" "${extra[@]}"
