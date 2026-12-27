#!/usr/bin/env bash
# Tests the whole live ISO built from the current HEAD: the build, the image against HEAD, both boot paths
# (BIOS and UEFI) and a live session. Every result is one PASS or FAIL line in iso/out/iso-test-<time>/report.txt.
# Usage: iso-test.sh [--reuse] [--skip-boot] [--iso PATH]
#   --reuse      use the newest ISO if it was built from this HEAD (its <iso>.built-from file says so)
#   --skip-boot  stop after the build and the image checks
#   --iso PATH   test that ISO instead of building one; the report then says HEAD was not checked
# VM_MEM=<MiB> sets the RAM of each test VM (default 2048).
set -uo pipefail

repo=$(git rev-parse --show-toplevel)
here=$(cd "$(dirname "$0")" && pwd)
skills=$repo/.claude/skills
vm_mem=${VM_MEM:-2048}
reuse=0
boot=1
given=""
while (($#)); do
    case $1 in
        --reuse) reuse=1 ;;
        --skip-boot) boot=0 ;;
        --iso) given=${2:?--iso needs a path}; shift ;;
        *) echo "usage: $0 [--reuse] [--skip-boot] [--iso PATH]" >&2; exit 2 ;;
    esac
    shift
done

head=$(git -C "$repo" rev-parse HEAD)
out="$repo/iso/out/iso-test-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out"
report="$out/report.txt"
: > "$report"
vms=()
# a socket path holds 107 characters at most, and a worktree under .claude/worktrees is longer
socks=$(mktemp -d /tmp/iso-test.XXXX) || exit 2

record() { echo "$1" | tee -a "$report"; }
newest_iso() { find "$repo/iso/out" -maxdepth 1 -name '*.iso' -printf '%T@ %p\n' 2>/dev/null | sort -rn | head -1 | cut -d' ' -f2-; }
stop_vms() {
    local pidfile pid
    for pidfile in "${vms[@]}"; do
        [[ -f $pidfile ]] || continue
        pid=$(<"$pidfile")
        # a pid is only ours while it is still running; a guest reboot leaves the pidfile behind
        if [[ -n $pid ]] && kill -0 "$pid" 2>/dev/null && grep -q qemu "/proc/$pid/comm" 2>/dev/null; then
            kill "$pid" 2>/dev/null
        fi
    done
    vms=()
    sleep 2
}
trap 'stop_vms; rm -rf "$socks"' EXIT

# 0. The build reads the working tree, so the ISO inputs must match HEAD before the result can be called HEAD's.
dirty=$(git -C "$repo" status --porcelain -- iso ':!iso/README.md' configs script install/packages_main install/copy-config.sh | head -5)
if [[ -z $dirty ]]; then
    record "PASS working tree matches HEAD for every ISO input"
else
    record "FAIL working tree has changes in ISO inputs, so the ISO would not be HEAD's: $(echo "$dirty" | tr '\n' ' ')"
    record "iso-test: stopped before the build; commit or stash the ISO inputs first"
    exit 1
fi

# 0b. The build folders are git-ignored, so a build never leaves them in a commit.
if git -C "$repo" check-ignore -q iso/work/ && git -C "$repo" check-ignore -q iso/out/; then
    record "PASS iso/work and iso/out are git-ignored"
else
    record "FAIL iso/work and iso/out are not both git-ignored"
fi

# 1. Build, reuse the newest ISO when it was built from this HEAD, or test the ISO given with --iso.
iso=$(newest_iso)
if [[ -n $given ]]; then
    iso=$(readlink -f "$given")
    [[ -f $iso ]] || { record "FAIL --iso: no such file: $given"; exit 1; }
    record "NOTE --iso given: this ISO was not built from HEAD ${head:0:7} in this run, so the HEAD claim is not checked"
elif ((reuse)) && [[ -n $iso && -f $iso.built-from && $(<"$iso.built-from") == "$head" ]]; then
    record "PASS build: reusing $(basename "$iso"), built from HEAD ${head:0:7}"
else
    "$repo/iso/build.sh" > "$out/build.log" 2>&1
    rc=$?
    iso=$(newest_iso)
    if ((rc == 0)) && [[ -f $iso ]]; then
        echo "$head" > "$iso.built-from"
        record "PASS build from HEAD ${head:0:7}: exit 0, $(basename "$iso")"
    else
        record "FAIL build from HEAD: exit $rc, see $out/build.log"
        record "iso-test: stopped, no ISO to test"
        exit 1
    fi
fi
record "ISO: $iso"

# 2. The image is HEAD's content, file for file, and the package set is the list.
if "$skills/sync-iso/scripts/sync-check.sh" "$iso" > "$out/sync-check.txt" 2>&1; then
    record "PASS image matches HEAD: $(tail -1 "$out/sync-check.txt")"
else
    record "FAIL image matches HEAD: $(tail -1 "$out/sync-check.txt")"
    grep -v '^sync-check:' "$out/sync-check.txt" | sed 's/^/  /' | tee -a "$report"
fi

# 3. Expectations from iso/README.md: what is left out, what is in, the logins, no personal data.
# A check script that dies part way must not leave its earlier PASS lines as the whole story: it has to finish.
"$here/image-checks.sh" "$repo" "$iso" > "$out/image.txt" 2>&1
image_rc=$?
cat "$out/image.txt" | tee -a "$report"
if ((image_rc == 0)) && grep -q '^image: [0-9]* passed, 0 failed$' "$out/image.txt"; then
    record "PASS image checks finished: $(tail -1 "$out/image.txt")"
else
    record "FAIL image checks did not finish cleanly (exit $image_rc): see $out/image.txt"
fi

# 4. The repo's static checks of the ISO profile (copy list against copy-config.sh, and the rest).
if "$skills/verify-ummitos/scripts/check-iso.sh" "$repo" > "$out/check-iso.txt" 2>&1; then
    record "PASS static ISO profile checks (check-iso.sh)"
else
    record "FAIL static ISO profile checks (check-iso.sh)"
    sed 's/^/  /' "$out/check-iso.txt" | tee -a "$report"
fi

# Only "not blank" is measured here. A text-only error screen passes it, so the PNG is also read by eye.
screen_check() { # ppm, name
    local png=${1%.ppm}.png err
    if err=$(python3 -I -c 'import sys
from PIL import Image, ImageStat
img = Image.open(sys.argv[1]).convert("RGB")
img.save(sys.argv[2])
sd = sum(ImageStat.Stat(img).stddev) / 3
sys.exit(0 if sd > 10 else 1)' "$1" "$png" 2>&1); then
        record "PASS $2: screen is not blank (look at $png: an error or login screen passes this too)"
    else
        record "FAIL $2: screen is blank, or the image step failed: ${err:-no output} ($png)"
    fi
}

screendump() { # monitor socket, ppm
    python3 -I -c 'import socket, sys, time
s = socket.socket(socket.AF_UNIX)
s.connect(sys.argv[1])
time.sleep(0.5)
s.sendall(("screendump " + sys.argv[2] + "\n").encode())
time.sleep(1.5)' "$1" "$2"
}

start_vm() { # name, qemu args...
    local name=$1
    shift
    qemu-system-x86_64 -enable-kvm -cpu host -m "$vm_mem" -smp 2 -no-reboot -display none -vga virtio \
        -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
        -pidfile "$out/$name.pid" -monitor "unix:$socks/$name.mon,server,nowait" "$@" \
        > "$out/$name.qemu.log" 2>&1 &
    vms+=("$out/$name.pid")
}

if ((boot)); then
    # 5. BIOS and UEFI boot: after two minutes the screen is not blank. Whether it is the right screen is judged from the PNG.
    for mode in bios uefi; do
        args=(-cdrom "$iso" -boot d)
        if [[ $mode == uefi ]]; then
            cp /usr/share/edk2/x64/OVMF_VARS.4m.fd "$out/OVMF_VARS.fd"
            args=(-drive "if=pflash,format=raw,readonly=on,file=/usr/share/edk2/x64/OVMF_CODE.4m.fd"
                  -drive "if=pflash,format=raw,file=$out/OVMF_VARS.fd" "${args[@]}")
        fi
        start_vm "boot-$mode" "${args[@]}"
        sleep 150
        screendump "$socks/boot-$mode.mon" "$out/boot-$mode.ppm"
        screen_check "$out/boot-$mode.ppm" "$mode boot"
        stop_vms
    done

    # 6. Live session: boot the ISO's own kernel and initramfs with a serial console, log in as ummitos, and run the checks.
    xorriso -osirrox on -indev "$iso" -extract /arch/boot/x86_64/vmlinuz-linux "$out/vmlinuz" >/dev/null 2>&1
    xorriso -osirrox on -indev "$iso" -extract /arch/boot/x86_64/initramfs-linux.img "$out/initramfs" >/dev/null 2>&1
    xorriso -osirrox on -indev "$iso" -extract /loader/entries/01-archiso-linux.conf "$out/entry.conf" >/dev/null 2>&1
    options=$(sed -n 's/^options *//p' "$out/entry.conf" 2>/dev/null)
    if [[ -f $out/vmlinuz && -f $out/initramfs && -n $options ]]; then
        "$repo/iso/build.sh" --print-packages > "$out/packages"
        start_vm live -cdrom "$iso" -kernel "$out/vmlinuz" -initrd "$out/initramfs" \
            -append "$options console=ttyS0,115200" -serial "unix:$socks/serial.sock,server,nowait"
        for _ in {1..120}; do [[ -S $socks/serial.sock ]] && break; sleep 0.5; done
        timeout 1800 python3 -I "$here/live-checks.py" "$socks/serial.sock" "$out/packages" "$out/serial-transcript.txt" > "$out/live.txt" 2>&1
        live_rc=$?
        cat "$out/live.txt" | tee -a "$report"
        if ((live_rc == 0)); then record "PASS live session: every check passed"; else record "FAIL live session: see $out/live.txt"; fi
        screendump "$socks/live.mon" "$out/live-desktop.ppm"
        screen_check "$out/live-desktop.ppm" "live desktop"
        stop_vms
    else
        record "FAIL live session: could not extract the kernel, initramfs or boot options from the ISO"
    fi
fi

pass=$(grep -c '^PASS' "$report")
fail=$(grep -c '^FAIL' "$report")
record "iso-test: $pass passed, $fail failed; report in $report"
if ((boot && !${#given})); then python3 "$repo/.claude/hooks/testgate.py" record iso-test --report "$report" --modes full; fi
((fail == 0))
