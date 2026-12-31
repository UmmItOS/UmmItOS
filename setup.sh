#!/usr/bin/env bash

COLOR_YELLOW=$(tput setaf 3)
COLOR_GREEN=$(tput setaf 2)
COLOR_GREY=$(tput setaf 8)
COLOR_DARK_RED=$(tput setaf 1)
COLOR_RESET=$(tput sgr0)

command_exists() {
    command -v "$1" &>/dev/null
}

prompt_yna() {
    local prompt_message="$1"
    local choice
    while true; do
        read -rp "${COLOR_GREEN}${prompt_message} (Y/N): ${COLOR_RESET}" choice || [[ -n $choice ]] || return 1
        case $choice in
            [Yy]*) return 0 ;;
            [Nn]*) return 1 ;;
            *) echo "${COLOR_DARK_RED}:: Please answer Y or N.${COLOR_RESET}" ;;
        esac
    done
}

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

check_paru() {
    if ! command_exists paru; then
        echo -e "${COLOR_YELLOW}:: paru is not installed.${COLOR_RESET}"
        if prompt_yna ":: Would you like to install paru?"; then
            echo -e "${COLOR_GREEN}:: Installing paru...${COLOR_RESET}"
            if ! (
                build=$(mktemp -d) || exit 1
                trap 'rm -rf "$build"' EXIT
                sudo pacman -S --needed --noconfirm base-devel &&
                git clone https://aur.archlinux.org/paru-bin.git "$build/paru-bin" &&
                cd "$build/paru-bin" &&
                git checkout 1f8f309d0a77ce6ff76d39900a0bc0a8b564cd71 || exit 1
                makepkg -si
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

repo_url='https://github.com/UmmItOS/UmmItOS.git'
repo='UmmItOS'

if prompt_yna "Do you want to run the script?"; then
    echo -e "${COLOR_GREEN}[+] Running setup script...${COLOR_RESET}"
else
    echo -e "${COLOR_GREY}[~] Exiting the program.${COLOR_RESET}"
    exit 0
fi

check_git
check_paru

if prompt_yna "Do you want to clone the repository?"; then
    echo -e "${COLOR_GREEN}[+] Cloning repository...${COLOR_RESET}"
    tag=$(git ls-remote --tags --refs "$repo_url" | sed 's|.*/||' | grep -xE 'v[0-9]+\.[0-9]+\.[0-9]+' | sort -V | tail -n 1)
    if [[ -n $tag ]] && git -c advice.detachedHead=false clone --branch "$tag" --depth 1 --shallow-submodules --recursive "$repo_url"; then
        echo -e "${COLOR_GREEN}[+] UmmItOS $tag cloned successfully.${COLOR_RESET}"
        cd "$repo" || exit 1
        if prompt_yna "Do you want to run the install script?"; then
            if [[ -f install-menu.sh ]]; then
                echo -e "${COLOR_GREEN}[+] Running install script...${COLOR_RESET}"
                bash install-menu.sh
            else
                echo -e "${COLOR_GREY}[~] No install script found.${COLOR_RESET}"
            fi
        else
            echo -e "${COLOR_GREY}[~] Install script not executed.${COLOR_RESET}"
        fi
    else
        echo -e "${COLOR_DARK_RED}[!] Cloning failed.${COLOR_RESET}"
    fi
else
    echo -e "${COLOR_GREY}[~] Repository not cloned.${COLOR_RESET}"
fi