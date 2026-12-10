#!/usr/bin/env bash

# Define colors (only if not already defined)
# shellcheck disable=SC2034
if [[ -z "$COLOR_YELLOW" ]]; then
    COLOR_YELLOW=$(tput setaf 3)
    COLOR_GREEN=$(tput setaf 2)
    COLOR_GREY=$(tput setaf 8)
    COLOR_DARK_RED=$(tput setaf 1)
    COLOR_BLUE=$(tput setaf 4)
    COLOR_CYAN=$(tput setaf 6)
    COLOR_MAGENTA=$(tput setaf 5)
    COLOR_RESET=$(tput sgr0)
fi

# Function to check if git is installed and offer to install it
check_git() {
    if ! command_exists git; then
        echo -e "${COLOR_YELLOW}:: git is not installed.${COLOR_RESET}"
        if prompt_yna ":: Would you like to install git?"; then
            echo -e "${COLOR_GREEN}:: Installing git...${COLOR_RESET}"
            if ! sudo pacman -S git --noconfirm; then
                echo -e "${COLOR_DARK_RED}:: Failed to install git.${COLOR_RESET}"
                exit 1
            fi
        else
            echo -e "${COLOR_GREY}:: Exiting...${COLOR_RESET}"
            exit 0
        fi
    fi
}

# Function to check if paru is installed and offer to install it
check_paru() {
    if ! command_exists paru; then
        echo -e "${COLOR_YELLOW}:: paru is not installed.${COLOR_RESET}"
        if prompt_yna ":: Would you like to install paru?"; then
            echo -e "${COLOR_GREEN}:: Installing paru...${COLOR_RESET}"
            # makepkg needs base-devel, which a minimal Arch install leaves out.
            if ! (
                sudo pacman -S --needed --noconfirm base-devel &&
                build=$(mktemp -d) &&
                git clone https://aur.archlinux.org/paru-bin.git "$build/paru-bin" &&
                cd "$build/paru-bin" || exit 1
                makepkg -si ${UMMITOS_UNATTENDED:+--noconfirm}
            ); then
                echo -e "${COLOR_DARK_RED}:: Failed to install paru.${COLOR_RESET}"
                exit 1
            fi
        else
            echo -e "${COLOR_DARK_RED}:: Exiting...${COLOR_RESET}"
            exit 0
        fi
    fi
}

# UMMITOS_UNATTENDED=1: no question is asked; prompt_yna answers yes, or no when its 2nd argument is n.
# Function to prompt for Yes/No
prompt_yna() {
    local prompt_message="$1"
    local choice
    if [[ -n $UMMITOS_UNATTENDED ]]; then
        echo "${COLOR_GREEN}${prompt_message} (unattended: ${2:-y})${COLOR_RESET}"
        [[ ${2:-y} != n ]]
        return
    fi
    while true; do
        # End of input is a no, or this would ask forever.
        read -rp "${COLOR_GREEN}${prompt_message} (Y/N): ${COLOR_RESET}" choice || [[ -n $choice ]] || return 1
        case $choice in
            [Yy]*) return 0 ;;
            [Nn]*) return 1 ;;
            *) echo "${COLOR_DARK_RED}:: Please answer Y or N.${COLOR_RESET}" ;;
        esac
    done
}

# Function to check if a command is available
command_exists() {
    command -v "$1" &>/dev/null
}

# Function to prompt for installation confirmation

# Function to print section headers
print_header() {
    echo "${COLOR_CYAN}================================${COLOR_RESET}"
    echo "${COLOR_CYAN}$1${COLOR_RESET}"
    echo "${COLOR_CYAN}================================${COLOR_RESET}"
}

# Function to check if configuration files exist
check_config_exists() {
    local file="$1"
    if [[ -f "$file" ]]; then
        echo "${COLOR_GREEN}   Configuration file exists${COLOR_RESET}"
        echo ""
    else
        echo "${COLOR_DARK_RED}   Configuration file not found${COLOR_RESET}"
        echo ""
    fi
}

# Function to prompt with a default value, allowing user to edit or accept
prompt_with_default() {
    local prompt_message="$1"
    local default_value="$2"
    local user_input
    local colored_prompt="${COLOR_GREEN}${prompt_message}${COLOR_RESET}"

    if [[ -n $UMMITOS_UNATTENDED ]]; then
        echo "$default_value"
        return 0
    fi

    IFS= read -r -e -p "$colored_prompt" -i "$default_value" user_input
    
    echo "$user_input"
}

# Function to backup a file with timestamp; pass "sudo" as the second argument for a root-owned file
backup_file() {
    local file="$1"
    if [[ -f "$file" ]]; then
        local backup_name
        backup_name="${file}.bak.$(date +%Y%m%d-%H%M%S)"
        ${2:+sudo} cp "$file" "$backup_name"
        echo "${COLOR_GREY}Backed up original file to ${backup_name}...${COLOR_RESET}"
        return 0
    else
        return 1
    fi
}

# Function to pause and wait for user input
pause_and_continue() {
    local message="${1:-Press any key to keep going :)}"
    [[ -n $UMMITOS_UNATTENDED ]] && return 0
    read -rp ":: ${message}"
}

# Function to check if running on a laptop
is_laptop() {
    [[ -f /sys/class/power_supply/BAT0/capacity ]]
}

# Function to check if AMD GPU is present
has_amdgpu() {
    lsmod | grep -q '^amdgpu\s'
}

# Function to check if Nvidia GPU is present
has_nvidiagpu() {
    lsmod | grep -q '^nvidia\s'
}

# Function to enable the Bluetooth stack
# bluez only ships the unit; nothing starts it, and the shell's Bluetooth menu
# has no adapter to talk to until it runs.
# The shell is the notification server now. A leftover daemon (swaync from an
# older UmmItOS) gets D-Bus-activated whenever the shell reloads, takes the
# notification name, and toasts silently stop.
retire_old_notifier() {
    if command_exists swaync; then
        systemctl --user mask swaync.service &> /dev/null &&
            echo "${COLOR_GREEN}:: Disabled the old swaync notification daemon.${COLOR_RESET}"
    fi
}

# Asks, then enables a systemd unit at boot. Args: unit (without .service), label.
enable_service() {
    local unit="$1" label="$2"
    if prompt_yna ":: Enable $label at boot?"; then
        if sudo systemctl enable --now "$unit.service"; then
            echo "${COLOR_GREEN}:: $label enabled.${COLOR_RESET}"
        else
            echo "${COLOR_DARK_RED}:: Failed to enable $label.${COLOR_RESET}"
            echo "${COLOR_YELLOW}:: You can enable it later with 'sudo systemctl enable --now $unit'${COLOR_RESET}"
        fi
    else
        echo "${COLOR_YELLOW}:: Skipping $label. Enable it later with 'sudo systemctl enable --now $unit'${COLOR_RESET}"
    fi
}

enable_bluetooth() {
    command_exists bluetoothctl || return 0
    if systemctl is-enabled bluetooth.service &> /dev/null; then
        echo "${COLOR_GREEN}:: Bluetooth is already enabled.${COLOR_RESET}"
        return 0
    fi
    enable_service bluetooth Bluetooth
}

# The shell's Wi-Fi menu talks to NetworkManager, so it must be the running network service.
enable_networkmanager() {
    command_exists NetworkManager || return 0
    if systemctl is-enabled NetworkManager.service &> /dev/null; then
        echo "${COLOR_GREEN}:: NetworkManager is already enabled.${COLOR_RESET}"
        return 0
    fi
    echo "${COLOR_YELLOW}:: The Wi-Fi menu needs NetworkManager. If you set up iwd or systemd-networkd, disable it first.${COLOR_RESET}"
    enable_service NetworkManager NetworkManager
}

# The 32-bit graphics packages live in multilib, which a fresh Arch leaves off. Returns 1 if it stays off.
ensure_multilib() {
    if grep -q '^\[multilib\]$' /etc/pacman.conf; then
        return 0
    fi

    if ! prompt_yna ":: Enable the multilib repository (32-bit graphics for games and Steam)?"; then
        echo "${COLOR_YELLOW}:: Skipping the 32-bit graphics packages.${COLOR_RESET}"
        return 1
    fi

    backup_file /etc/pacman.conf sudo
    # Uncomment the stock section, or add one where there is none (trimmed images).
    if grep -q '^#\[multilib\]$' /etc/pacman.conf; then
        sudo sed -i '/^#\[multilib\]$/{N;s/^#\[multilib\]\n#Include/[multilib]\nInclude/}' /etc/pacman.conf
    else
        printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' | sudo tee -a /etc/pacman.conf > /dev/null
    fi

    # A full upgrade, not -Sy alone: installing only the GPU packages against a fresh database is a partial upgrade.
    if grep -q '^\[multilib\]$' /etc/pacman.conf && paru -Syu; then
        echo "${COLOR_GREEN}:: multilib enabled.${COLOR_RESET}"
        return 0
    fi
    echo "${COLOR_DARK_RED}:: Could not enable multilib; skipping the 32-bit graphics packages.${COLOR_RESET}"
    return 1
}
