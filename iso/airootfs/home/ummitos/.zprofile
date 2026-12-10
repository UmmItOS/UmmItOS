# Live session: start the desktop on tty1, once.
if [[ -z $WAYLAND_DISPLAY && $XDG_VTNR == 1 && -z $UMMITOS_STARTED ]]; then
    export UMMITOS_STARTED=1
    if command -v start-hyprland >/dev/null; then start-hyprland; else Hyprland; fi
fi
