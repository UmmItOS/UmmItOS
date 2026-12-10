#!/usr/bin/env bash
# A QEMU/KVM + UEFI VM booted from the official Arch ISO, driven over a serial socket; for end-to-end install tests.
# usage: install-vm.sh fetch | up iso|disk|live | login | key <qemu key>... | mirrors | exec '<cmd>' [seconds] | down | reset
# VM_DISPLAY=gtk shows a window (default: none). State lives in ~/.local/state/verify-ummitos/vm, never in /tmp.
set -euo pipefail

# The ISO is pinned: archinstall's config schema changes between releases, so a newer ISO is a deliberate bump.
ISO=archlinux-2026.12.01-x86_64.iso
ISO_SHA256=f8afaefe7db7f33017f6b510526f565867b4482977c68e8b2d3b6471f274f468
MIRROR=https://geo.mirror.pkgbuild.com/iso/2026.12.01
D=${VM_DIR:-$HOME/.local/state/verify-ummitos/vm}
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$D"

fetch() {
    if [[ ! -f $D/$ISO ]]; then
        curl -fL --retry 3 -o "$D/$ISO.part" "$MIRROR/$ISO"
        mv "$D/$ISO.part" "$D/$ISO"
    fi
    echo "$ISO_SHA256  $D/$ISO" | sha256sum -c - >/dev/null || { echo "ISO checksum mismatch" >&2; exit 1; }
    curl -fsSL -o "$D/$ISO.sig" "$MIRROR/$ISO.sig"
    gpg --dearmor < /usr/share/pacman/keyrings/archlinux.gpg > "$D/keyring.gpg" 2>/dev/null
    gpgv --keyring "$D/keyring.gpg" "$D/$ISO.sig" "$D/$ISO" >/dev/null 2>&1 || { echo "ISO signature not good" >&2; exit 1; }
    # The ISO's folders are read-only, so a second fetch could not replace them.
    mkdir -p "$D/boot"
    chmod -R u+w "$D/boot"
    bsdtar --no-same-permissions -xf "$D/$ISO" -C "$D/boot" arch/boot/x86_64 loader/entries/01-archiso-linux.conf
    echo "iso ok: $ISO"
}

up() {
    # A second up used to delete the running VM's pid file and socket, leaving it unreachable with the disk locked.
    if [[ -f $D/qemu.pid ]] && kill -0 "$(<"$D/qemu.pid")" 2>/dev/null; then
        echo "already running (pid $(<"$D/qemu.pid")): down first" >&2; exit 1
    fi
    [[ -f $D/boot/arch/boot/x86_64/vmlinuz-linux ]] || { echo "run fetch first" >&2; exit 1; }
    [[ -f $D/disk.qcow2 ]] || qemu-img create -q -f qcow2 "$D/disk.qcow2" 24G
    [[ -f $D/OVMF_VARS.fd ]] || cp /usr/share/edk2/x64/OVMF_VARS.4m.fd "$D/OVMF_VARS.fd"
    rm -f "$D/ser.sock" "$D/qemu.pid" "$D/serial.log" "$D/mon.sock"
    # Sized from the host (a quarter of the cores, half of what is free), so a smaller or busier machine still runs it; VM_CPUS and VM_MEM override.
    local cpus=${VM_CPUS:-$(($(nproc) / 4))} mem=${VM_MEM:-$(($(awk '/MemAvailable/ {print int($2 / 1024)}' /proc/meminfo) / 2))}
    ((cpus >= 2)) || cpus=2; ((cpus <= 8)) || cpus=8
    ((mem >= 3072)) || mem=3072; ((mem <= 6144)) || mem=6144
    echo "vm: $cpus cores, $mem MB"
    local extra=()
    if [[ ${1:-iso} == live ]]; then
        # UmmItOS's own live ISO, booted the way a PC would (UEFI, its own boot menu), not through the official kernel.
        local isos=("$HERE"/../../../../iso/out/*.iso) live
        live=${VM_LIVE_ISO:-${isos[-1]}}
        [[ -f $live ]] || { echo "no live ISO: run iso/build.sh or set VM_LIVE_ISO" >&2; exit 1; }
        extra=(-drive "file=$live,if=none,id=live,format=raw,readonly=on" -device "virtio-blk-pci,drive=live,bootindex=0")
    elif [[ ${1:-iso} == iso ]]; then
        # The ISO's own kernel is booted directly (no menu to press a key in); a virtio disk is found, a cdrom was not.
        local opts; opts=$(sed -n 's/^options *//p' "$D/boot/loader/entries/01-archiso-linux.conf")
        extra=(-drive "file=$D/$ISO,if=virtio,format=raw,readonly=on" -kernel "$D/boot/arch/boot/x86_64/vmlinuz-linux" -initrd "$D/boot/arch/boot/x86_64/initramfs-linux.img" -append "$opts console=ttyS0,115200")
    fi
    # A window gets a GPU with 3D (virgl) and a full-HD screen: the default VGA has no 3D, so Hyprland drew everything on the CPU and crawled.
    local display=${VM_DISPLAY:-none} gpu=()
    if [[ $display == gtk ]]; then display=gtk,gl=on; gpu=(-device "virtio-vga-gl,xres=${VM_RES_X:-1920},yres=${VM_RES_Y:-1080}"); fi
    setsid nohup qemu-system-x86_64 -enable-kvm -cpu host -smp "$cpus" -m "$mem" -display "$display" "${gpu[@]}" -no-reboot \
        -drive if=pflash,format=raw,readonly=on,file=/usr/share/edk2/x64/OVMF_CODE.4m.fd \
        -drive if=pflash,format=raw,file="$D/OVMF_VARS.fd" \
        -drive file="$D/disk.qcow2",if=virtio,format=qcow2 \
        -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
        -chardev "socket,id=ser,path=$D/ser.sock,server=on,wait=off,logfile=$D/serial.log" -serial chardev:ser \
        -monitor "unix:$D/mon.sock,server,nowait" -pidfile "$D/qemu.pid" "${extra[@]}" > "$D/qemu.log" 2>&1 &
    for _ in {1..80}; do [[ -S $D/ser.sock && -f $D/qemu.pid ]] && { echo "up pid $(<"$D/qemu.pid")"; return; }; sleep 0.5; done
    cat "$D/qemu.log" >&2; exit 1
}

# The three fastest Taiwan mirrors, measured from here: the ISO's random list picked stuck ones ("Operation too slow") and archinstall's own Taiwan list did too.
# taipei.mirror.pkgbuild.com still stalls pacstrap after it ranks well: with it left out a full install took 2 minutes, with it over 20.
mirrors() {
    python3 -I "$HERE/install-vm-serial.py" "$D/ser.sock" exec "reflector --country Taiwan --protocol https --sort rate --number 3 --download-timeout 5 --exclude taipei.mirror.pkgbuild.com --save /etc/pacman.d/mirrorlist && grep -c ^Server /etc/pacman.d/mirrorlist" 120
}

down() {
    [[ -f $D/qemu.pid ]] && kill "$(<"$D/qemu.pid")" 2>/dev/null || true
    rm -f "$D/qemu.pid" "$D/ser.sock" "$D/mon.sock"; echo down
}

case ${1:-} in
fetch) fetch ;;
up) up "${2:-iso}" ;;
key) shift; python3 -I -c 'import socket,sys,time
s=socket.socket(socket.AF_UNIX); s.connect(sys.argv[1])
for k in sys.argv[2:]: s.sendall(("sendkey "+k+"\n").encode()); time.sleep(0.4)
time.sleep(0.5)' "$D/mon.sock" "$@" ;;
login | exec) exec python3 -I "$HERE/install-vm-serial.py" "$D/ser.sock" "$@" ;;
mirrors) mirrors ;;
down) down ;;
reset) down; rm -f "$D/disk.qcow2" "$D/OVMF_VARS.fd"; echo "disk and firmware variables erased" ;;
*) sed -n '2,4p' "$0" >&2; exit 2 ;;
esac
