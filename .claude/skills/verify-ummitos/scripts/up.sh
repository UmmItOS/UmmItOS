#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
if [[ -f $STACK/stack.env ]]; then echo "A stack is already up ($STACK). Run down.sh first." >&2; exit 1; fi
if [[ -e $STACK && ! -f $MARKER ]]; then echo "$STACK exists but up.sh did not create it; refusing to start." >&2; exit 1; fi
mkdir -p "$STACK" && chmod 700 "$STACK" && touch "$MARKER"
mkdir -p "$STACK/run" "$STACK/home/.config/quickshell" && chmod 700 "$STACK/run"
RUN_ID=$(date +%Y%m%d-%H%M%S)
EVIDENCE=$EVIDENCE_ROOT/$RUN_ID; mkdir -p "$EVIDENCE"
ln -sfn "$REPO/configs/quickshell" "$STACK/home/.config/quickshell/$CONFIG_ID"
mkdir -p "$STACK/home/script/misc" && cp "$REPO/script/misc/proc-hogs.sh" "$STACK/home/script/misc/"
cp -r "$REPO/configs/hypr" "$STACK/hypr"
sed -i '/require("hyprland.autostart")/d; /require("hyprland.permissions")/d; 0,/^hl\.monitor(/s|^hl\.monitor(.*|hl.monitor({ output = "", mode = "1920x1080@60", position = "auto", scale = 1 })|' "$STACK/hypr/hyprland.lua"
hyprctl eval 'hl.window_rule({ name = "verify-ummitos-nested", match = { class = "^aquamarine$" }, workspace = "special:verify silent" })' >/dev/null
# shellcheck disable=SC2016
env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$STACK/home" USER="$USER" XDG_RUNTIME_DIR="$STACK/run" \
    WAYLAND_DISPLAY="$PARENT_RUNTIME/${WAYLAND_DISPLAY:-wayland-1}" XDG_DATA_DIRS=/usr/local/share:/usr/share \
    setsid dbus-run-session -- sh -c 'echo "$DBUS_SESSION_BUS_ADDRESS" > "$1/bus"; exec start-hyprland -- -c "$1/hypr/hyprland.lua"' sh "$STACK" \
    > "$STACK/hyprland.log" 2>&1 &
echo $! > "$STACK/session.pid"
for _ in $(seq 100); do
    sig=""; for d in "$STACK"/run/hypr/*/; do [[ -d $d ]] && sig=$(basename "$d"); done
    if [[ -n $sig ]]; then
        sock=$STACK/run/hypr/$sig/.socket2.sock; len=$(printf %s "$sock" | wc -c)
        if ((len >= 108)); then echo "Hyprland socket path is $len bytes (max 107): $sock" >&2; "$(dirname "$0")/down.sh" >&2; exit 1; fi
    fi
    if [[ -n $sig ]] && XDG_RUNTIME_DIR="$STACK/run" HYPRLAND_INSTANCE_SIGNATURE=$sig hyprctl -j monitors >/dev/null 2>&1; then break; fi
    sleep 0.1
done
[[ -n ${sig:-} ]] || { echo "Nested Hyprland did not start; see $STACK/hyprland.log" >&2; exit 1; }
wl=""; for w in "$STACK"/run/wayland-[0-9]*; do [[ -S $w ]] && wl=$(basename "$w"); done
cat > "$STACK/stack.env" <<ENV
RUN_ID=$RUN_ID
EVIDENCE=$EVIDENCE
NESTED_SIG=$sig
NESTED_WAYLAND=$wl
NESTED_BUS=$(cat "$STACK/bus")
ENV
# shellcheck disable=SC1091
source "$STACK/stack.env"
in_stack hyprctl output create headless VERIFY >/dev/null
for _ in $(seq 50); do in_stack hyprctl -j monitors | grep -q '"VERIFY"' && break; sleep 0.1; done
in_stack hyprctl eval 'hl.monitor({ output = "VERIFY", mode = "1920x1080@60", position = "0x0", scale = 1 })' >/dev/null
in_stack hyprctl eval 'hl.monitor({ output = "WAYLAND-1", disabled = true })' >/dev/null
mask=(); for n in /dev/video* /dev/media*; do [[ -c $n ]] && mask+=(--ro-bind /dev/null "$n"); done
# shellcheck disable=SC2016
in_stack sh -c 'echo $$ > "$1/qs.pid"; shift; exec setsid "$@"' sh "$STACK" bwrap --dev-bind / / "${mask[@]}" qs -c "$CONFIG_ID" > "$STACK/qs.out" 2>&1 &
for _ in $(seq 150); do
    grep -q 'Configuration Loaded' "$STACK/qs.out" 2>/dev/null && break
    sleep 0.2
done
grep -q 'Configuration Loaded' "$STACK/qs.out" || { echo "qs did not load; see $STACK/qs.out" >&2; exit 1; }
echo "up: run $RUN_ID, evidence in $EVIDENCE"
