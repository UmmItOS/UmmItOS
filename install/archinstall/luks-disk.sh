#!/usr/bin/env bash

set -euo pipefail

disk=${1:?usage: luks-disk.sh /dev/<disk>}
[[ -b $disk ]] || { echo "luks-disk: $disk is not a disk" >&2; exit 1; }
[[ -d /sys/firmware/efi ]] || { echo "luks-disk: full encryption needs a UEFI boot" >&2; exit 1; }

p=$disk
[[ $disk == *[0-9] ]] && p=${disk}p

iter_time=${UMMITOS_LUKS_ITER_TIME:-}
while [[ ! $iter_time =~ ^[1-9][0-9]{2,4}$ ]]; do
	echo 'How long should unlocking the disk take (cryptsetup --iter-time)? Longer is harder to guess but slower at every boot, and GRUB can need several times as long.'
	read -rp 'Milliseconds, 100 to 99999 [2000]: ' iter_time < /dev/tty
	iter_time=${iter_time:-2000}
done

umount -R /mnt 2>/dev/null || true
swapoff -a
vgchange -an vol >/dev/null 2>&1 || true
cryptsetup close crypt 2>/dev/null || true
echo "==> Wiping $disk and creating GPT + 512 MiB EFI (${p}1) + LUKS (${p}2)..."
wipefs --all --force "$disk" >/dev/null
sfdisk --quiet "$disk" <<'PARTS'
label: gpt
size=512MiB, type=U
type=L
PARTS
udevadm settle
mkfs.fat -F32 "${p}1" >/dev/null

echo "==> [3/5] Set LUKS2 disk encryption passphrase on ${p}2 (asks twice to confirm)"
if [[ -n ${UMMITOS_LUKS_PASS:-} ]]; then
	printf '%s' "$UMMITOS_LUKS_PASS" | cryptsetup luksFormat --batch-mode --type luks2 --pbkdf pbkdf2 --iter-time "$iter_time" --key-file - "${p}2"
else
	cryptsetup luksFormat --batch-mode --type luks2 --pbkdf pbkdf2 --iter-time "$iter_time" --verify-passphrase "${p}2"
fi
echo "==> [4/5] Unlock LUKS2 container on ${p}2 (enter the passphrase you just set)"
if [[ -n ${UMMITOS_LUKS_PASS:-} ]]; then
	printf '%s' "$UMMITOS_LUKS_PASS" | cryptsetup open --key-file - "${p}2" crypt
else
	cryptsetup open "${p}2" crypt
fi

echo "==> Creating LVM volumes (4G swap, 50% root, remaining home), formatting btrfs, and mounting /mnt..."
pvcreate -ff -y /dev/mapper/crypt >/dev/null
vgcreate vol /dev/mapper/crypt >/dev/null
lvcreate -y -L 4G vol -n swap >/dev/null
lvcreate -y -l 50%FREE vol -n root >/dev/null
lvcreate -y -l 100%FREE vol -n home >/dev/null
mkswap /dev/vol/swap >/dev/null
mkfs.btrfs -q -f /dev/vol/root
mkfs.btrfs -q -f /dev/vol/home

mount /dev/vol/root /mnt
mkdir -p /mnt/home /mnt/boot/efi
mount /dev/vol/home /mnt/home
mount "${p}1" /mnt/boot/efi
swapon /dev/vol/swap
