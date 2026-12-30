#!/usr/bin/env bash
# shellcheck disable=SC1091

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PARENT_DIR="$(dirname "$SCRIPT_DIR")"

source "$PARENT_DIR/lib/common.sh"
source "$PARENT_DIR/lib/display-utils.sh"

read_packages_from_file() {
    local file_path="$1"
    local -n packages_array=$2

    packages_array=()

    if [[ ! -f "$file_path" ]]; then
        echo "${COLOR_DARK_RED}:: Package file not found: $file_path${COLOR_RESET}"
        return 1
    fi

    while IFS= read -r package; do
        if [[ -n "$package" ]]; then
            packages_array+=("$package")
        fi
    done < "$file_path"

    return 0
}

install_packages_with_paru() {
    local -n packages=$1
    local package_type="$2"

    local total_packages=${#packages[@]}

    if (( total_packages == 0 )); then
        echo "${COLOR_YELLOW}:: No ${package_type} packages to install.${COLOR_RESET}"
        return 0
    fi

    if prompt_yna ":: Install these ${package_type} packages? - Total Package (${total_packages})"; then
        local status=0
        paru -S --needed ${UMMITOS_UNATTENDED:+--noconfirm} "${packages[@]}" || status=$?

        pause_and_continue "${package_type} packages installed completed. Press any key to keep going :)"
        clear
        return "$status"
    else
        echo "${COLOR_YELLOW}:: Skipping ${package_type} package installation.${COLOR_RESET}"

        pause_and_continue "${package_type} packages installation skipped. Press any key to keep going :)"
        clear
    fi
}

display_packages() {
    local -n packages=$1
    local package_type="$2"

    echo "${COLOR_GREEN}:: ${package_type} packages to be installed${COLOR_RESET}"

    local total_packages=${#packages[@]}

    if (( total_packages == 0 )); then
        echo "${COLOR_YELLOW}   No packages found.${COLOR_RESET}"
        return 1
    fi

    mapfile -t formatted_packages < <(printf "%s\n" "${packages[@]}" | column)
    printf "${COLOR_GREY}%s${COLOR_RESET}\n" "${formatted_packages[@]}"

    return 0
}

install_main_packages() {
    # shellcheck disable=SC2034
    local main_packages=()

    if read_packages_from_file "./install/packages_main" main_packages; then
        display_packages main_packages "Main"
        install_packages_with_paru main_packages "main"
    fi
}

install_gpu_packages() {
    if has_nvidiagpu; then
        echo "${COLOR_YELLOW}:: Nvidia GPU detected, but unfortunatly, this script is not support Nvidia GPU.${COLOR_RESET}"
        echo "${COLOR_YELLOW}:: NVIDIA is not supported: this script installs drivers for AMD and Intel GPUs only.${COLOR_RESET}"
        echo "${COLOR_YELLOW}:: So, feel free to contribute to this script to support Nvidia GPU XD${COLOR_RESET}"
    fi

    local lists=() list
    has_amdgpu && lists+=(./install/packages_gpu)
    has_intelgpu && lists+=(./install/packages_gpu_intel)
    if ((${#lists[@]} == 0)); then
        echo "${COLOR_YELLOW}:: No AMD or Intel GPU detected. Skipping GPU package installation.${COLOR_RESET}"
        return 0
    fi

    # shellcheck disable=SC2034
    local gpu_packages=() vendor_packages=()

    for list in "${lists[@]}"; do
        read_packages_from_file "$list" vendor_packages || return 0
        gpu_packages+=("${vendor_packages[@]}")
    done
    # a laptop with two GPUs lists mesa twice
    mapfile -t gpu_packages < <(printf '%s\n' "${gpu_packages[@]}" | awk '!seen[$0]++')

    if ! ensure_multilib; then
        local kept=() package
        for package in "${gpu_packages[@]}"; do
            [[ $package == multilib/* ]] || kept+=("$package")
        done
        gpu_packages=("${kept[@]}")
    fi
    display_packages gpu_packages "GPU"
    install_packages_with_paru gpu_packages "GPU"
}

install_laptop_packages() {
    if ! is_laptop; then
        echo "${COLOR_YELLOW}:: Not a laptop. Skipping laptop package installation.${COLOR_RESET}"
        return 0
    fi

    # shellcheck disable=SC2034
    local laptop_packages=()

    if read_packages_from_file "./install/packages_laptop" laptop_packages; then
        display_packages laptop_packages "Laptop"
        install_packages_with_paru laptop_packages "laptop"
    fi
}

install_sf_pro() {
    local mark=/usr/share/fonts/SF-Pro/.sha256
    if [[ -f $mark ]]; then
        echo "${COLOR_GREEN}:: SF Pro is already installed. Skipping.${COLOR_RESET}"
        return 0
    fi

    if ! grep -q '^\[ummitos\]$' /etc/pacman.conf; then
        backup_file /etc/pacman.conf sudo
        printf '\n[ummitos]\nSigLevel = Optional\nServer = https://github.com/UmmItOS/pacman-repo/releases/latest/download\n' |
            sudo tee -a /etc/pacman.conf > /dev/null || return 1
    fi

    paru -Syu --needed ${UMMITOS_UNATTENDED:+--noconfirm} ummitos/apple-fonts || return 1
    # pacman exits 0 even when the package could not download the fonts
    [[ -f $mark ]] || sudo get-sf-pro
}

install_gsr_hook() {
    command -v gpu-screen-recorder &> /dev/null || return 0
    sudo install -Dm644 "$PARENT_DIR/configs/pacman/ummitos-gsr-nocap.hook" /etc/pacman.d/hooks/ummitos-gsr-nocap.hook &&
        sudo setcap -r /usr/bin/gsr-kms-server 2> /dev/null
    return 0
}

install_all_packages() {
    display_banner_start

    install_main_packages

    install_gpu_packages

    if is_laptop; then
        display_laptop_banner
        install_laptop_packages
    fi

    enable_bluetooth
    enable_networkmanager
    retire_old_notifier
    install_gsr_hook
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    install_all_packages
fi