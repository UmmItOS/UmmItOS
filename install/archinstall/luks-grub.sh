#!/usr/bin/env bash
# Runs in the new system (archinstall custom_commands, in the chroot) when the disk was encrypted by hand
# (LUKS2 with PBKDF2, LVM on top, the EFI partition at /boot/efi, so GRUB can unlock an encrypted /boot).
# It does what archinstall cannot with such a layout: initramfs hooks, the GRUB settings, GRUB itself.
# Style: https://style.ysap.sh/

set -euo pipefail

esp=/boot/efi
id=UmmItOS

root_dev=$(findmnt -no SOURCE /)
# The LUKS mapping under the root volume, and the partition it is made from.
crypt_name=$(lsblk -nrso NAME,TYPE "$root_dev" | awk '$2 == "crypt" { print $1; exit }')
[[ -n $crypt_name ]] || { echo "luks-grub: no LUKS device under $root_dev" >&2; exit 1; }
crypt_dev=$(cryptsetup status "$crypt_name" | awk '$1 == "device:" { print $2 }')
uuid=$(blkid -s UUID -o value "$crypt_dev")
mountpoint -q "$esp" || { echo "luks-grub: nothing is mounted at $esp" >&2; exit 1; }

pacman -S --noconfirm --needed grub efibootmgr lvm2 cryptsetup

# sd-encrypt reads rd.luks.name; sd-vconsole needs this file.
echo "KEYMAP=us" > /etc/vconsole.conf
sed -i 's/^HOOKS=.*/HOOKS=(systemd autodetect microcode modconf kms keyboard sd-vconsole sd-encrypt block lvm2 filesystems fsck)/' /etc/mkinitcpio.conf

sed -i "s|^#\?GRUB_ENABLE_CRYPTODISK=.*|GRUB_ENABLE_CRYPTODISK=y|" /etc/default/grub
grep -q '^GRUB_ENABLE_CRYPTODISK=y' /etc/default/grub || echo 'GRUB_ENABLE_CRYPTODISK=y' >> /etc/default/grub
grep -q "rd.luks.name=$uuid" /etc/default/grub \
	|| sed -i "s|^GRUB_CMDLINE_LINUX_DEFAULT=\"\(.*\)\"|GRUB_CMDLINE_LINUX_DEFAULT=\"\1 rd.luks.name=$uuid=$crypt_name root=$root_dev\"|" /etc/default/grub

# It exits 1 in the install chroot even for a good image (archinstall's own run does too), so the image is checked instead.
mkinitcpio -P || echo "luks-grub: mkinitcpio reported errors; checking the image" >&2
grep -q 'cryptsetup' < <(lsinitcpio /boot/initramfs-linux.img) || { echo "luks-grub: the initramfs has no cryptsetup" >&2; exit 1; }
grub-install --target=x86_64-efi --efi-directory="$esp" --bootloader-id="$id" --recheck
grub-mkconfig -o /boot/grub/grub.cfg
