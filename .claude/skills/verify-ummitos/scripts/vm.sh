#!/usr/bin/env bash
# The short way to use install-vm.sh. usage: vm.sh start | install | boot | live | log | key | exec '<cmd>' [seconds] | status | down | reset
#   start    live ISO up, logged in as root, Taiwan mirrors set (ready for commands)
#   install  start if needed, then install UmmItOS's archinstall config (user ummitos, password ummitos-test) and stop serving it; `install luks` does the full-encryption choice (GRUB passphrase and disk passphrase: ummitos)
#   boot     boot what was installed, in a window (VM_DISPLAY=none for no window); serves the repo copy the first boot clones
#   live     boot UmmItOS's own live ISO from iso/out (VM_LIVE_ISO to pick one), in a window
#   log      follow what the VM prints on its serial console (the first boot shows its progress here)
#   key      send keys to the window, QEMU names: vm.sh key meta_l-h  (a letter, or modifier-letter)
#   down     stop the VM and the config server; reset also erases the disk
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
VM=$HERE/install-vm.sh
D=${VM_DIR:-$HOME/.local/state/verify-ummitos/vm}
PORT=8000

running() { [[ -f $D/qemu.pid ]] && kill -0 "$(<"$D/qemu.pid")" 2>/dev/null; }

# The config server is found by its port and command line, never by matching a name alone: something else may own 8000.
serve_pid() {
    local p
    p=$(ss -ltnp "sport = :$PORT" 2>/dev/null | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2 || true)
    [[ -n $p && $(tr '\0' ' ' < "/proc/$p/cmdline") == *"http.server"*"$D/e2e"* ]] && echo "$p" || true
}

# git daemon is the same: it supports the shallow clone the first-boot script makes, which a plain http server cannot.
git_pid() {
    local p
    p=$(ss -ltnp "sport = :9418" 2>/dev/null | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2 || true)
    [[ -n $p && $(tr '\0' ' ' < "/proc/$p/cmdline") == *daemon*"$D/e2e"* ]] && echo "$p" || true
}

stop_serve() {
    local p
    p=$(serve_pid); [[ -z $p ]] || kill "$p"
    p=$(git_pid); [[ -z $p ]] || kill "$p"
}

start() {
    if running; then echo "already running; vm.sh down first for a fresh ISO"; return; fi
    "$VM" fetch
    "$VM" up iso
    "$VM" login
    "$VM" mirrors
    # down stops the servers, so a start after a down needs them again or the guest gets "Connection refused" on every fetch.
    serve
    echo "ready: vm.sh exec '<cmd>'  or  vm.sh install"
}

serve() {
    if [[ -z $(serve_pid) ]]; then
        setsid nohup python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$D/e2e" > /dev/null 2>&1 &
        sleep 1
    fi
    if [[ -z $(git_pid) ]]; then
        setsid nohup git daemon --reuseaddr --listen=127.0.0.1 --port=9418 --base-path="$D/e2e" --export-all "$D/e2e" > /dev/null 2>&1 &
        sleep 1
    fi
}

# install [luks]: luks runs install.sh's full-encryption choice (disk, LUKS and LVM made by luks-disk.sh) instead of the default layout.
install() {
    local config=config.json build=()
    if [[ ${1:-} == luks ]]; then config="config-luks.json"; build=(luks); fi
    running || start
    python3 -I "$HERE/install-e2e-config.py" "$D/e2e" "${build[@]}"
    serve
    # A dead server on the port made two runs wait 30 minutes for a config that never came; fail at once instead.
    curl -fsS --max-time 5 -o /dev/null "http://127.0.0.1:$PORT/$config" || { echo "port $PORT does not serve the config (another program holds it?)" >&2; return 1; }
    # archinstall needs a foreground tty, which exec gives it; (exit $rc) hands the status back without ending the shell.
    local rc=0
    local run='archinstall --config-url http://10.0.2.2:8000/config.json --creds-url http://10.0.2.2:8000/creds.json --silent'
    [[ ${1:-} == luks ]] && run='UMMITOS_BASE=http://10.0.2.2:8000 UMMITOS_CHOICE=full UMMITOS_DISK=/dev/vda UMMITOS_YES=1 UMMITOS_LUKS_PASS=ummitos UMMITOS_ARCHINSTALL_ARGS="--creds-url http://10.0.2.2:8000/creds.json --silent" bash <(curl -fsSL http://10.0.2.2:8000/install.sh) </dev/null'
    # Something in the luks install reads the tty and eats exec's end marker, so exec waited to its timeout; stdin from /dev/null keeps the marker for the shell.
    # shellcheck disable=SC2016  # $rc and the quotes belong to the guest's shell
    "$VM" exec "umount -R /mnt 2>/dev/null; $run 2>&1 | tee /root/ai.log; rc=\${PIPESTATUS[0]}; (exit \$rc)" 1800 || rc=$?
    stop_serve
    if ((rc == 0)); then echo "installed: vm.sh boot, then log in as ummitos / ummitos-test"; else echo "install failed (rc $rc); the log is /root/ai.log in the VM" >&2; fi
    return "$rc"
}

case ${1:-} in
start) start ;;
install) install "${2:-}" ;;
live) running && "$VM" down; VM_DISPLAY=${VM_DISPLAY:-gtk} "$VM" up live ;;
boot) running && "$VM" down; serve; VM_DISPLAY=${VM_DISPLAY:-gtk} "$VM" up disk ;;
log) exec tail -n 40 -F "$D/serial.log" ;;
key) shift; "$VM" key "$@" ;;
exec) shift; "$VM" exec "$@" ;;
status) if running; then echo "running (pid $(<"$D/qemu.pid"))"; else echo "stopped"; fi; [[ -z $(serve_pid) ]] || echo "config server up on $PORT" ;;
down) stop_serve; "$VM" down ;;
reset) stop_serve; "$VM" reset ;;
*) sed -n '2,6p' "$0" >&2; exit 2 ;;
esac
