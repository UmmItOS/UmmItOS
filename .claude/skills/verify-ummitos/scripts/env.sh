# shellcheck shell=bash disable=SC2034
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)
PARENT_RUNTIME=${PARENT_RUNTIME:-/run/user/$(id -u)}
STACK=$PARENT_RUNTIME/vu
MARKER=$STACK/.verify-ummitos
EVIDENCE_ROOT=${XDG_STATE_HOME:-$HOME/.local/state}/verify-ummitos/runs
CONFIG_ID=ummitos-test
# shellcheck disable=SC1091
[[ -f $STACK/stack.env ]] && source "$STACK/stack.env"
in_stack() {
    env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$STACK/home" USER="$USER" \
        XDG_RUNTIME_DIR="$STACK/run" XDG_CONFIG_HOME="$STACK/home/.config" XDG_STATE_HOME="$STACK/home/.local/state" \
        XDG_CACHE_HOME="$STACK/home/.cache" XDG_DATA_DIRS="/usr/local/share:/usr/share" \
        WAYLAND_DISPLAY="$NESTED_WAYLAND" HYPRLAND_INSTANCE_SIGNATURE="$NESTED_SIG" \
        DBUS_SESSION_BUS_ADDRESS="$NESTED_BUS" QT_QPA_PLATFORM=wayland "$@"
}
