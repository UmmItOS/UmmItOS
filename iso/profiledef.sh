#!/usr/bin/env bash
# shellcheck disable=SC2034

iso_name="ummitos-live"
iso_label="UMMITOS_LIVE"
iso_publisher="UmmItOS <https://github.com/UmmItOS/UmmItOS>"
iso_application="UmmItOS live session"
iso_version="$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y.%m.%d)"
install_dir="arch"
bootmodes=('bios.syslinux'
           'uefi.systemd-boot')
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '3' '-b' '1M')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/root"]="0:0:750"
)
