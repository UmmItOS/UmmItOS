#!/usr/bin/env bash
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
VM=$HERE/install-vm.sh
D=${VM_DIR:-$HOME/.local/state/verify-ummitos/vm}
PORT=8000

running() { [[ -f $D/qemu.pid ]] && kill -0 "$(<"$D/qemu.pid")" 2>/dev/null; }

serve_pid() {
    local p
    p=$(ss -ltnp "sport = :$PORT" 2>/dev/null | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2 || true)
    [[ -n $p && $(tr '\0' ' ' < "/proc/$p/cmdline") == *"http.server"*"$D/e2e"* ]] && echo "$p" || true
}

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
    serve
    "$VM" exec "printf '#!/usr/bin/env bash\nexport UMMITOS_BASE=http://10.0.2.2:%s\nexec bash <(curl -fsSL http://10.0.2.2:%s/install.sh)\n' '$PORT' '$PORT' > /usr/local/bin/run_ummitos && chmod +x /usr/local/bin/run_ummitos"
    echo "ready: vm.sh exec '<cmd>', vm.sh install, or run_ummitos in VM"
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

install() {
    local config=config.json build=()
    if [[ ${1:-} == luks ]]; then config="config-luks.json"; build=(luks); fi
    running || start
    python3 -I "$HERE/install-e2e-config.py" "$D/e2e" "${build[@]}"
    serve
    curl -fsS --max-time 5 -o /dev/null "http://127.0.0.1:$PORT/$config" || { echo "port $PORT does not serve the config (another program holds it?)" >&2; return 1; }
    local rc=0
    local run='archinstall --config-url http://10.0.2.2:8000/config.json --creds-url http://10.0.2.2:8000/creds.json --silent </dev/null'
    [[ ${1:-} == luks ]] && run='UMMITOS_BASE=http://10.0.2.2:8000 UMMITOS_CHOICE=full UMMITOS_DISK=/dev/vda UMMITOS_YES=1 UMMITOS_LUKS_PASS=ummitos UMMITOS_LUKS_ITER_TIME=2000 UMMITOS_USER=ummitos UMMITOS_PASS=ummitos-test bash <(curl -fsSL http://10.0.2.2:8000/install.sh) </dev/null'
    # shellcheck disable=SC2016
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
