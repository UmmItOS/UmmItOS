#!/usr/bin/env bash
# shellcheck disable=SC2016
# NvChad: what the repo wires up, then prefetch_nvim_plugins in a scratch home. Needs the network (about 30 s).

repo=$(cd "$(dirname "$0")/../../../.." && pwd)
work=$(mktemp -d) || exit 2
trap 'rm -rf "$work"' EXIT

failed=0
check() {
	if [[ $2 == "$3" ]]; then echo "ok   $1"; else
		echo "FAIL $1: expected '$2', got '$3'"
		failed=1
	fi
}
has() { grep -qE -- "$2" "$repo/$1" && echo yes || echo no; }

n=0
for f in init.lua lua/chadrc.lua lua/configs/lazy.lua; do [[ -f $repo/configs/nvim/$f ]] && n=$((n + 1)); done
check "configs/nvim has init.lua, chadrc.lua and the lazy config" 3 "$n"
check "copy-config.sh copies configs/nvim" yes "$(has install/copy-config.sh '^ *"\$PARENT_DIR/configs/nvim\|')"
check "the ISO copy list has configs/nvim" yes "$(has iso/copy-list '^configs/nvim\|\.config/nvim$')"
check "packages_main has neovim" yes "$(has install/packages_main '^extra/neovim$')"
check "packages_main has ripgrep (Telescope live grep)" yes "$(has install/packages_main '^extra/ripgrep$')"
check ".zshrc sets EDITOR and VISUAL to nvim" yes "$(has configs/.zshrc '^export EDITOR=nvim VISUAL=nvim$')"
check "env.lua sets EDITOR and VISUAL to nvim" 2 "$(grep -cE '^hl.env\("(EDITOR|VISUAL)", "nvim"\)' "$repo/configs/hypr/hyprland/env.lua")"

home=$work/home
mkdir -p "$home/.config"
sed -n '/^prefetch_nvim_plugins() {/,/^}/p' "$repo/install/copy-config.sh" > "$work/fn.sh"
run() { # extra env for git; prints what the function says
	env HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" XDG_STATE_HOME="$home/.local/state" \
		XDG_CACHE_HOME="$home/.cache" "$@" bash -c 'COLOR_BLUE= COLOR_GREEN= COLOR_YELLOW= COLOR_RESET=; config_dir=$HOME/.config; source "$1"; prefetch_nvim_plugins' _ "$work/fn.sh" 2>&1
}
lazy=$home/.local/share/nvim/lazy/NvChad

out=$(run)
check "prefetch: no NvChad config means no download" "" "$out"

cp -R "$repo/configs/nvim" "$home/.config/nvim"
out=$(run GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=url.http://127.0.0.1:9/.insteadOf GIT_CONFIG_VALUE_0=https://github.com/)
check "prefetch: offline says so and does not claim success" yes "$([[ $out == *"Could not download"* && $out != *"plugins installed"* ]] && echo yes || echo no)"
check "prefetch: offline leaves no NvChad" no "$([[ -d $lazy ]] && echo yes || echo no)"

rm -rf "$home/.local"
out=$(run)
check "prefetch: online installs the plugins" yes "$([[ $out == *"plugins installed"* && -d $lazy ]] && echo yes || echo no)"
check "prefetch: base46 wrote its cache" yes "$([[ -f $home/.local/share/nvim/base46/defaults ]] && echo yes || echo no)"

exit "$failed"
