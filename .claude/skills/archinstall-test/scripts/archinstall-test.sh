#!/usr/bin/env bash
# Tests the archinstall install path: static checks (--static), the shipped config (--standard), full
# encryption (--luks) or all three (--all). One PASS or FAIL line per expectation goes to
# iso/out/archinstall-test-<time>/report.txt; the run exits 1 on any FAIL and stops what it started.
set -uo pipefail

repo=$(git rev-parse --show-toplevel)
verify=$repo/.claude/skills/verify-ummitos/scripts
vm=$verify/vm.sh
ivm=$verify/install-vm.sh
D=${VM_DIR:-$HOME/.local/state/verify-ummitos/vm}
export VM_DIR=$D VM_DISPLAY=none

case ${1:-} in
    --static | --standard | --luks | --all) mode=$1 ;;
    *) echo "usage: $0 --static | --standard | --luks | --all" >&2; exit 2 ;;
esac

out="$repo/iso/out/archinstall-test-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out" || exit 2
report="$out/report.txt"
log="$out/checks.txt"
: > "$report"
fails=0
pids=()

rec() { # one PASS or FAIL line, counted
    echo "$1" | tee -a "$report"
    case $1 in FAIL*) fails=$((fails + 1)) ;; esac
}
check() { # label, command...: PASS when the command exits 0
    local label=$1 o rc
    shift
    o=$("$@" 2>&1); rc=$?
    printf '== %s (exit %s)\n%s\n' "$label" "$rc" "$o" >> "$log"
    if ((rc == 0)); then rec "PASS $label"; return 0; fi
    rec "FAIL $label: exit $rc, see $log"; return 1
}
remote() { # label, command: runs in the live ISO's serial shell; PASS when it exits 0
    local label=$1 o rc
    o=$("$ivm" exec "$2" 600 2>&1); rc=$?
    printf '== %s (exit %s)\n%s\n' "$label" "$rc" "$o" >> "$log"
    if ((rc == 0)); then rec "PASS $label"; return 0; fi
    rec "FAIL $label: exit $rc, see $log"; return 1
}

vm_running() { [[ -f $D/qemu.pid ]] && kill -0 "$(<"$D/qemu.pid")" 2>/dev/null; }
port_busy() {
    local p
    for p in 8000 9418; do
        [[ $(ss -ltn "sport = :$p" 2>/dev/null) == *LISTEN* ]] && return 0
    done
    return 1
}
record_vm() { [[ -f $D/qemu.pid ]] && pids+=("$(<"$D/qemu.pid")"); return 0; }
record_servers() { # the config and git servers vm.sh starts: their listeners, by pid
    local p port
    for port in 8000 9418; do
        p=$(ss -ltnp "sport = :$port" 2>/dev/null | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2)
        [[ -n $p ]] && pids+=("$p")
    done
    return 0
}
stop_all() { # kills the recorded pids, then vm.sh down removes the state files
    local p
    ((${#pids[@]})) || return 0
    for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done
    sleep 2
    "$ivm" down > /dev/null 2>&1
    pids=()
}
trap stop_all EXIT

wait_for() { # text, from line, seconds: prints the line where the text first shows, from that line on
    local end=$((SECONDS + $3)) n
    while ((SECONDS < end)); do
        n=$(tail -n +"$2" "$D/serial.log" 2> /dev/null | grep -n -F -m1 -- "$1" | cut -d: -f1)
        if [[ -n $n ]]; then echo $((n + $2 - 1)); return 0; fi
        sleep 5
    done
    return 1
}
wait_exit() { # the reboot ends QEMU (it runs with -no-reboot); give it five minutes
    local end=$((SECONDS + 300))
    while vm_running && ((SECONDS < end)); do sleep 2; done
    return 0
}
unlock() { # full encryption: the passphrase at GRUB, then again at the initramfs prompt
    sleep 60
    "$ivm" key u m m i t o s ret
    sleep 60
    "$ivm" key u m m i t o s ret
}
boot_disk() { # kind: starts the installed disk; full encryption types the passphrase after each start
    if port_busy; then rec "FAIL $1: port 8000 or 9418 is in use by another program"; return 1; fi
    "$vm" boot > /dev/null 2>&1 || return 1
    record_vm
    record_servers
    if [[ $1 == luks ]]; then unlock; fi
    return 0
}

run_static() {
    check "static: check-archinstall-config.mjs: both configs are valid for archinstall 4.5" node "$verify/check-archinstall-config.mjs"
    check "static: check-installer.sh: the installer helpers pass" "$verify/check-installer.sh"
    check "static: check-nvim.sh: NvChad is wired into the installer and its plugin download works (needs the network)" "$verify/check-nvim.sh"
    check "static: shellcheck passes on install/archinstall/*.sh" shellcheck "$repo"/install/archinstall/*.sh
    check "static: bash -n passes on install/archinstall/*.sh" bash -c 'for f; do bash -n "$f" || exit 1; done' _ "$repo"/install/archinstall/*.sh
    check "static: install-e2e-config.py compiles" python3 -I -c 'import sys; compile(open(sys.argv[1]).read(), sys.argv[1], "exec")' "$verify/install-e2e-config.py"
    check "static: gen-standard-config.py compiles" python3 -I -c 'import sys; compile(open(sys.argv[1]).read(), sys.argv[1], "exec")' "$repo/install/archinstall/gen-standard-config.py"
}

install_flow() { # standard or luks: install, read the disk from a second ISO boot, then boot the disk twice
    local kind=$1 luks=0 rc dirty mounts login_at done_at label
    local args=(install)
    if [[ $kind == luks ]]; then luks=1; args+=(luks); fi
    if vm_running || port_busy; then
        rec "FAIL $kind: a VM is running in $D, or port 8000 or 9418 is in use; run vm.sh down first"; return 1
    fi
    dirty=$(git -C "$repo" status --porcelain -- install/archinstall install/packages_main .claude/skills/verify-ummitos/scripts | head -3)
    if [[ -n $dirty ]]; then
        rec "FAIL $kind: uncommitted changes in the install path, so the VM would not test HEAD: $(tr '\n' ' ' <<< "$dirty")"; return 1
    fi

    "$vm" reset > /dev/null 2>&1
    "$vm" "${args[@]}" > "$out/$kind-install.txt" 2>&1; rc=$?
    record_vm
    if ((rc != 0)); then rec "FAIL $kind: the install exits $rc, see $out/$kind-install.txt"; return 1; fi
    rec "PASS $kind: the install exits 0"

    stop_all
    if ! "$ivm" up iso > "$out/$kind-iso.txt" 2>&1; then rec "FAIL $kind: the ISO did not boot to read the disk"; return 1; fi
    record_vm
    "$ivm" login >> "$out/$kind-iso.txt" 2>&1
    if ((luks)); then
        mounts='printf %s ummitos | cryptsetup open --key-file - /dev/vda2 crypt && vgchange -ay vol && mount /dev/vol/root /mnt && mount /dev/vol/home /mnt/home && mount /dev/vda1 /mnt/boot/efi'
    else
        mounts='mount /dev/vda2 /mnt && mount /dev/vda1 /mnt/boot'
    fi
    remote "$kind: the installed disk mounts at /mnt" "$mounts" || { rec "FAIL $kind: the checks on the installed disk did not run"; return 1; }

    remote "$kind: hostname is arch" 'grep -qx arch /mnt/etc/hostname'
    remote "$kind: user ummitos is uid 1000 and in wheel" 'arch-chroot /mnt id -u ummitos | grep -qx 1000 && arch-chroot /mnt id -nG ummitos | tr " " "\n" | grep -qx wheel'
    remote "$kind: git, base-devel and curl are installed" 'arch-chroot /mnt pacman -Q git base-devel curl > /dev/null'
    remote "$kind: the first-boot script is installed and its unit is enabled" 'test -x /mnt/usr/local/bin/ummitos-first-boot && test -f /mnt/etc/systemd/system/ummitos-first-boot.service && test -L /mnt/etc/systemd/system/multi-user.target.wants/ummitos-first-boot.service'
    remote "$kind: greetd and the tty1 login wait for the first boot" 'grep -q ^ConditionPathExists=/var/lib/ummitos/first-boot.done /mnt/etc/systemd/system/greetd.service.d/ummitos-first-boot.conf && grep -q ^ConditionPathExists=/var/lib/ummitos/first-boot.done /mnt/etc/systemd/system/getty@tty1.service.d/ummitos-first-boot.conf'
    if ((luks)); then
        remote "$kind: GRUB is installed, opens the encrypted /boot, and its config exists" 'arch-chroot /mnt pacman -Q grub > /dev/null && grep -q "^GRUB_ENABLE_CRYPTODISK=y" /mnt/etc/default/grub && test -f /mnt/boot/grub/grub.cfg'
        remote "$kind: the initramfs has cryptsetup" 'arch-chroot /mnt lsinitcpio /boot/initramfs-linux.img | grep -q cryptsetup'
        remote "$kind: fstab lists / and /home" "grep -qE '[[:space:]]/[[:space:]]' /mnt/etc/fstab && grep -qE '[[:space:]]/home[[:space:]]' /mnt/etc/fstab"
    else
        remote "$kind: GRUB is installed and its config is on /boot" 'arch-chroot /mnt pacman -Q grub > /dev/null && test -f /mnt/boot/grub/grub.cfg'
        remote "$kind: fstab lists / and /boot" "grep -qE '[[:space:]]/[[:space:]]' /mnt/etc/fstab && grep -qE '[[:space:]]/boot[[:space:]]' /mnt/etc/fstab"
    fi

    stop_all
    if ! boot_disk "$kind"; then rec "FAIL $kind: the installed disk did not start"; return 1; fi
    done_at=$(wait_for '== done; rebooting' 1 1800)
    cp -f "$D/serial.log" "$out/$kind-boot1.log" 2> /dev/null
    if [[ -z $done_at ]]; then rec "FAIL $kind: the first boot did not finish within 30 min, see $out/$kind-boot1.log"; return 1; fi
    rec "PASS $kind: the first boot finishes (its done line is on the serial console, then it reboots)"

    wait_exit
    stop_all
    if ! boot_disk "$kind"; then rec "FAIL $kind: the installed disk did not start after the first boot"; return 1; fi
    login_at=$(wait_for 'login:' 1 900)
    cp -f "$D/serial.log" "$out/$kind-boot2.log" 2> /dev/null
    label="$kind: the installed disk boots to a login prompt"
    if ((luks)); then label="$kind: typing the passphrase at GRUB and at the initramfs reaches the login prompt"; fi
    if [[ -n $login_at ]]; then rec "PASS $label"; else rec "FAIL $label: no login prompt within 15 min, see $out/$kind-boot2.log"; fi
    if [[ -n $login_at ]]; then nvchad_stage "$kind" "$mounts"; fi
    return 0
}
nvchad_stage() { # kind, mounts: after the first boot the cloned repo has the NvChad config, and it installs for the user
    local kind=$1 sync
    stop_all
    if ! "$ivm" up iso >> "$out/$kind-iso.txt" 2>&1; then rec "FAIL $kind: the ISO did not boot to read the disk after the first boot"; return 1; fi
    record_vm
    "$ivm" login >> "$out/$kind-iso.txt" 2>&1
    remote "$kind: the installed disk mounts again at /mnt" "$2" || return 1
    remote "$kind: the first boot left its done mark, removed its passwordless sudo rule and disabled its unit" 'test -f /mnt/var/lib/ummitos/first-boot.done && test ! -e /mnt/etc/sudoers.d/99-ummitos-first-boot && test ! -L /mnt/etc/systemd/system/multi-user.target.wants/ummitos-first-boot.service'
    remote "$kind: the first-boot clone has the NvChad config" 'test -f /mnt/home/ummitos/UmmItOS/configs/nvim/lua/chadrc.lua' || return 1
    remote "$kind: neovim and ripgrep install (the dry-run first boot skips packages_main, so the test adds them)" 'arch-chroot /mnt pacman -S --noconfirm --needed neovim ripgrep > /dev/null' || return 1
    sync=$(cat <<'EOS'
arch-chroot /mnt runuser -u ummitos -- env HOME=/home/ummitos bash -c "cd ~ && mkdir -p .config && cp -R UmmItOS/configs/nvim .config/nvim && nvim --headless -c 'Lazy! sync' -c qa; test -d .local/share/nvim/lazy/NvChad && test -f .local/share/nvim/base46/defaults"
EOS
)
    remote "$kind: NvChad installs for the user on the installed system (Lazy! sync, needs the network)" "$sync"
}
run_install() { install_flow "$1"; stop_all; }

echo "NOTE HEAD $(git -C "$repo" rev-parse --short HEAD): the first boot clones the committed HEAD; configs and scripts come from the working tree" | tee -a "$report"
case $mode in
    --static) run_static ;;
    --standard) run_install standard ;;
    --luks) run_install luks ;;
    --all) run_static; run_install standard; run_install luks ;;
esac
echo "archinstall-test: $(grep -c '^PASS' "$report") passed, $fails failed; report in $report" | tee -a "$report"
modes=${mode#--}
[[ $modes == all ]] && modes=static,standard,luks
python3 "$repo/.claude/hooks/testgate.py" record archinstall-test --report "$report" --modes "$modes"
((fails == 0))
