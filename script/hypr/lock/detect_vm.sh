#!/usr/bin/env bash

grep -qx 'autolock=0' "${XDG_CONFIG_HOME:-$HOME/.config}/ummitos/desktop.conf" 2> /dev/null && exit 0

BLUE='\e[34m'
GREEN='\e[32m'
RESET='\e[0m'

check_locked() {
    if [[ "$(qs -c ummitos ipc call lock isLocked 2>/dev/null)" == "true" ]]; then
        echo -e "${BLUE}:: The screen is already locked.${RESET}"
        return 0
    else
        return 1
    fi
}

lock_screen() {
    bash "$(dirname "$0")/lock.sh"
}

check_qemu_and_lock() {
    if pgrep -u "$USER" -x "qemu-system-x86" > /dev/null; then
        echo -e "${BLUE}:: QEMU is running.${RESET}"

        notify-send -a Lock "Lock" \
                    "$(cat ~/script/hypr/lock/message_lock_qemu)" \
                    --app-name="Lock"
    else
        echo -e "${GREEN}:: QEMU is not running. Checking if the screen is already locked...${RESET}"

        if check_locked; then
            return
        fi

        notify-send -a Lock "Lock" \
                    "$(cat ~/script/hypr/lock/message_lock)" \
                    --app-name="Lock"

        sleep 15
        lock_screen
    fi
}

if command -v qemu-system-x86_64 > /dev/null; then
    echo -e "${GREEN}:: QEMU is installed. Checking if qemu-system is launched or not...${RESET}"
    check_qemu_and_lock
else
    echo -e "${BLUE}:: QEMU is not installed. Checking if the screen is already locked...${RESET}"

    if check_locked; then
        exit 0
    fi

    lock_screen
fi
