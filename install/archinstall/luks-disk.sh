#!/usr/bin/env bash
# Wipes a disk and mounts the UmmItOS full-encryption layout at /mnt, for archinstall's pre-mounted mode.
# EFI partition (/boot/efi) + LUKS2 with PBKDF2 (GRUB cannot open argon2) holding LVM: swap, root and home on btrfs.
# usage: luks-disk.sh /dev/<disk>      UMMITOS_LUKS_PASS skips the passphrase prompts (tests only)
# Style: https://style.ysap.sh/

set -euo pipefail

disk=${1:?usage: luks-disk.sh /dev/<disk>}
[[ -b $disk ]] || { echo "luks-disk: $disk is not a disk" >&2; exit 1; }
[[ -d /sys/firmware/efi ]] || { echo "luks-disk: full encryption needs a UEFI boot" >&2; exit 1; }

# nvme0n1 and mmcblk0 name their partitions nvme0n1p1; sda names them sda1.
p=$disk
[[ $disk == *[0-9] ]] && p=${disk}p

# A retry after a failed run finds the old volumes still open, which would block the wipe.
umount -R /mnt 2>/dev/null || true
swapoff -a
vgchange -an vol >/dev/null 2>&1 || true
cryptsetup close crypt 2>/dev/null || true
wipefs --all --force "$disk" >/dev/null
sfdisk --quiet "$disk" <<'PARTS'
label: gpt
size=512MiB, type=U
type=L
PARTS
udevadm settle
mkfs.fat -F32 "${p}1" >/dev/null

if [[ -n ${UMMITOS_LUKS_PASS:-} ]]; then
	printf '%s' "$UMMITOS_LUKS_PASS" | cryptsetup luksFormat --batch-mode --type luks2 --pbkdf pbkdf2 --key-file - "${p}2"
	printf '%s' "$UMMITOS_LUKS_PASS" | cryptsetup open --key-file - "${p}2" crypt
else
	cryptsetup luksFormat --type luks2 --pbkdf pbkdf2 --verify-passphrase "${p}2"
	cryptsetup open "${p}2" crypt
fi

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
