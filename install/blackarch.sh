#!/usr/bin/env bash
# shellcheck disable=SC1091

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PARENT_DIR="$(dirname "$SCRIPT_DIR")"

source "$PARENT_DIR/lib/common.sh"
source "$PARENT_DIR/lib/display-utils.sh"

# sha256 of https://blackarch.org/strap.sh, checked 2026-12-15
STRAP_SHA256=dc0737cc75d64d03e9ec2212f989f17cdcf0162c2db5980e256093e293abfb8b
STRAP_URL=https://blackarch.org/strap.sh
TOOLSET=blackarch-officials

has_blackarch_repo() {
    grep -qx '\[blackarch\]' /etc/pacman.conf
}

add_blackarch_repo() {
    local dir rc
    if has_blackarch_repo; then
        echo "${COLOR_GREEN}:: The blackarch repository is already set up.${COLOR_RESET}"
        return 0
    fi
    dir=$(mktemp -d) || return 1
    echo "${COLOR_BLUE}:: Fetching strap.sh...${COLOR_RESET}"
    if ! curl -fsSL "$STRAP_URL" -o "$dir/strap.sh"; then
        echo "${COLOR_DARK_RED}:: Could not download $STRAP_URL${COLOR_RESET}"
        rm -rf "$dir"
        return 1
    fi
    if ! printf '%s  %s\n' "$STRAP_SHA256" "$dir/strap.sh" | sha256sum -c -; then
        echo "${COLOR_DARK_RED}:: strap.sh is not the copy this installer pinned.${COLOR_RESET}"
        echo "${COLOR_YELLOW}:: Read $STRAP_URL, then update STRAP_SHA256 in $0.${COLOR_RESET}"
        rm -rf "$dir"
        return 1
    fi
    chmod +x "$dir/strap.sh"
    echo "${COLOR_BLUE}:: Installing the BlackArch keyring and mirror list...${COLOR_RESET}"
    # shortcut: setsid keeps strap.sh off /dev/tty, which skips its full-upgrade question; drop it if strap ever needs an answer
    sudo setsid -w "$dir/strap.sh" < /dev/null
    rc=$?
    rm -rf "$dir"
    return "$rc"
}

install_pentest_tools() {
    echo "${COLOR_BLUE}:: Installing $TOOLSET, the 190 tools BlackArch calls official...${COLOR_RESET}"
    sudo pacman -S --needed --noconfirm "$TOOLSET"
}

main() {
    if [[ $EUID -eq 0 ]]; then
        echo "${COLOR_DARK_RED}:: Run this as your user, not root; it calls sudo itself.${COLOR_RESET}"
        return 1
    fi
    add_blackarch_repo || return 1
    install_pentest_tools || return 1
    echo "${COLOR_GREEN}:: BlackArch tools are in. 'pacman -Sg | grep blackarch' lists the groups.${COLOR_RESET}"
}

main "$@"
