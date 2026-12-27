#!/usr/bin/env bash
# shellcheck disable=SC1091

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PARENT_DIR="$(dirname "$SCRIPT_DIR")"

source "$PARENT_DIR/lib/common.sh"
source "$PARENT_DIR/lib/display-utils.sh"

config_dir="$HOME/.config"

copy_any() {
    local src="$1" dest="$2"
    if [[ -d "$src" ]]; then
        mkdir -p "$dest"
        cp -rv "$src/." "$dest"
    else
        cp -rv "$src" "$dest"
    fi
}

safe_copy() {
    local src="$1"
    local dest="$2"
    local name="$3"
    local current="$4"
    local total="$5"
    
    echo "${COLOR_BLUE}[$current/$total] Processing $name configuration...${COLOR_RESET}"
    
    mkdir -p "$(dirname "$dest")"
    
    if [[ -d "$dest" ]] || [[ -f "$dest" ]]; then
        echo "${COLOR_YELLOW}:: $name already exists at $dest${COLOR_RESET}"
        local replace=0
        if [[ -n ${UMMITOS_UNATTENDED:-} ]]; then
            backup_file "$dest" || true
            replace=1
        elif prompt_yna ":: Do you want to overwrite existing $name configuration?" n; then
            replace=1
        fi
        if ((replace)); then
            echo "${COLOR_GREEN}:: [$current/$total] Overwriting $name configuration...${COLOR_RESET}"
            copy_any "$src" "$dest"
            pause_and_continue
        else
            echo "${COLOR_YELLOW}:: [$current/$total] Skipping $name configuration copy.${COLOR_RESET}"
            pause_and_continue
        fi
    else
        echo "${COLOR_GREEN}:: [$current/$total] Copying $name configuration...${COLOR_RESET}"
        copy_any "$src" "$dest"
    fi
}

prefetch_nvim_plugins() {
    # only our own copy: a config the person kept is not ours to sync
    [[ -f $config_dir/nvim/lua/chadrc.lua ]] && command -v nvim >/dev/null || return 0
    local log="${XDG_CACHE_HOME:-$HOME/.cache}/ummitos-nvim-sync.log"
    echo "${COLOR_BLUE}:: Downloading the Neovim plugins (needs the network)...${COLOR_RESET}"
    mkdir -p "$(dirname "$log")"
    # nvim exits 0 even when the download failed, so look for what it should have fetched
    timeout 600 nvim --headless "+Lazy! sync" +qa >"$log" 2>&1
    if [[ -d ${XDG_DATA_HOME:-$HOME/.local/share}/nvim/lazy/NvChad ]]; then
        echo "${COLOR_GREEN}:: Neovim plugins installed.${COLOR_RESET}"
    else
        echo "${COLOR_YELLOW}:: Could not download them; nvim will do it on its first launch (log: $log)${COLOR_RESET}"
    fi
}

record_repo_path() {
    local state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/ummitos"
    mkdir -p "$state_dir"
    echo "$PARENT_DIR" > "$state_dir/repo-path"
    git -C "$PARENT_DIR" update-ref refs/ummitos/applied HEAD 2> /dev/null || true
}

set_zsh_default() {
    if [[ "$SHELL" == "/usr/bin/zsh" ]]; then
        echo "${COLOR_GREEN}:: We're detected that ZSH is already set as default shell!${COLOR_RESET}"
        return 0
    else
        echo "${COLOR_YELLOW}:: Setting zsh as default shell...${COLOR_RESET}"
        local chsh_cmd=(chsh)
        [[ -n $UMMITOS_UNATTENDED ]] && chsh_cmd=(sudo chsh)
        if "${chsh_cmd[@]}" -s /usr/bin/zsh ${UMMITOS_UNATTENDED:+"$USER"}; then
            echo "${COLOR_GREEN}:: zsh set as default shell.${COLOR_RESET}"
            return 0
        else
            echo "${COLOR_DARK_RED}:: Failed to set zsh as default shell.${COLOR_RESET}"
            echo "${COLOR_YELLOW}:: You can manually set zsh as default shell later with: chsh -s /usr/bin/zsh${COLOR_RESET}"
            return 1
        fi
    fi
}

copy_all_configs() {
    if prompt_yna ":: Copy configuration files?"; then
        local steps=(
            "$PARENT_DIR/configs/hypr|$config_dir/hypr|Hyprland"
            "$PARENT_DIR/configs/kitty|$config_dir/kitty|Kitty"
            "$PARENT_DIR/configs/fastfetch|$config_dir/fastfetch|Fastfetch"
            "$PARENT_DIR/configs/mpv|$config_dir/mpv|MPV"
            "$PARENT_DIR/configs/yazi|$config_dir/yazi|Yazi"
            "$PARENT_DIR/configs/nvim|$config_dir/nvim|Neovim"
            "$PARENT_DIR/configs/quickshell|$config_dir/quickshell/ummitos|Quickshell"
            "$PARENT_DIR/script|$HOME/script|Scripts"
            "$PARENT_DIR/iso/wallpaper|$HOME/.wallpaper|Wallpapers"
            "$PARENT_DIR/configs/.zshrc|$HOME/.zshrc|zsh"
            "$PARENT_DIR/configs/starship.toml|$config_dir/starship.toml|Starship"
            "$PARENT_DIR/configs/brave-flags.conf|$config_dir/brave-flags.conf|Brave flags"
        )
        local i src dest name
        for i in "${!steps[@]}"; do
            IFS='|' read -r src dest name <<< "${steps[$i]}"
            if [[ $name == zsh ]]; then
                echo "${COLOR_GREEN}:: Basic Configuration files copied successfully.${COLOR_RESET}"
                echo "${COLOR_GREEN}:: Now setting zsh as default shell...${COLOR_RESET}"
                set_zsh_default
            fi
            safe_copy "$src" "$dest" "$name" "$((i + 1))" "${#steps[@]}"
        done
        prefetch_nvim_plugins
        record_repo_path

        echo "${COLOR_GREEN}:: All the files copied successfully.${COLOR_RESET}"
        pause_and_continue
    else
        echo "${COLOR_YELLOW}:: Skipping configuration file copying and updates.${COLOR_RESET}"
        echo "${COLOR_GREEN}:: You can copy the configuration files manually later.${COLOR_RESET}"
    fi
}

main() {
    display_config_banner

    copy_all_configs
}

main
