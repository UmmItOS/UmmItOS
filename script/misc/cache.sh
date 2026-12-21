#!/usr/bin/env bash

# shellcheck source=script/misc/_ui.sh
source "$(dirname "$0")/_ui.sh"

# cache.sh scan             one line per cache that has something in it: id, bytes, 1 if sudo is needed
# cache.sh ids              every id this script knows
# cache.sh clean ID...      list them, ask for Enter, then empty them (sudo asks for the password here)
# UMMITOS_DRY_RUN=1         print what clean would run, remove nothing, ask nothing

cache_home=${XDG_CACHE_HOME:-$HOME/.cache}

ids=(pacman paru docker npm pip cargo go yarn electron thumbnails)

declare -A label=(
    [pacman]="Pacman package downloads"
    [paru]="AUR clones and builds (paru)"
    [docker]="Docker unused images, build cache and networks"
    [npm]="npm cache"
    [pip]="pip cache"
    [cargo]="Cargo downloaded crates"
    [go]="Go build cache"
    [yarn]="Yarn cache"
    [electron]="Electron downloads"
    [thumbnails]="Picture thumbnails"
)

declare -A path=(
    [pacman]=${UMMITOS_PACMAN_CACHE:-/var/cache/pacman/pkg}
    [paru]=$cache_home/paru
    [npm]=$HOME/.npm/_cacache
    [pip]=$cache_home/pip
    [cargo]=${CARGO_HOME:-$HOME/.cargo}/registry/cache
    [go]=$cache_home/go-build
    [yarn]=$cache_home/yarn
    [electron]=$cache_home/electron
    [thumbnails]=$cache_home/thumbnails
)

needs_sudo() { [[ $1 == pacman ]]; }

bytes_of() {
    # du exits 1 on a folder it cannot read (pacman keeps root-only download-* ones); its total is still right
    du -sb -- "$1" 2> /dev/null | cut -f1
}

# only what the clean would delete: the newest version of an installed package stays, so most of the folder is not cache
pacman_bytes() {
    command -v paccache &> /dev/null || return 0
    { paccache -dvk1 -c "${path[pacman]}"; paccache -dvuk0 -c "${path[pacman]}"; } 2> /dev/null | grep -E '\.pkg\.tar' | sort -u |
        while IFS= read -r f; do stat -c %s -- "${path[pacman]}/$f" 2> /dev/null; done | paste -sd+ | bc 2> /dev/null
}

docker_bytes() {
    command -v docker &> /dev/null || return 0
    local lines
    lines=$(timeout 5 docker system df --format '{{.Type}}|{{.Reclaimable}}' 2> /dev/null) || return 0
    # Images and Build Cache only: Local Volumes hold data, not cache
    grep -E '^(Images|Build Cache)\|' <<< "$lines" | cut -d'|' -f2 | sed 's/ .*//; s/B$//' | numfmt --from=si 2> /dev/null | paste -sd+ | bc 2> /dev/null
}

# networks no container uses, stopped ones included: no size, but each keeps a bridge interface in the network list
# (`docker network prune` would also take the network a stopped container is set to start on)
docker_unused_networks() {
    command -v docker &> /dev/null || return 0
    local all used
    all=$(timeout 5 docker network ls --filter dangling=true --format '{{.Name}}' 2> /dev/null) || return 0
    used=$(timeout 5 docker ps -a --format '{{.Networks}}' 2> /dev/null) || return 0
    grep -vxF -f <(tr ',' '\n' <<< "$used") <<< "$all"
}

remove_docker_networks() {
    local net failed=0
    while read -r net; do
        run docker network rm "$net" || failed=1
    done < <(docker_unused_networks)
    return "$failed"
}

size_of() {
    case $1 in
        docker) docker_bytes ;;
        pacman) pacman_bytes ;;
        *) bytes_of "${path[$1]}" ;;
    esac
}

known() {
    local id
    for id in "${ids[@]}"; do [[ $id == "$1" ]] && return 0; done
    return 1
}

human() { numfmt --to=iec --suffix=B "${1:-0}"; }

run() {
    if [[ -n ${UMMITOS_DRY_RUN:-} ]]; then
        printf 'would run: %s\n' "$*"
    else
        "$@"
    fi
}

clean_one() {
    case $1 in
        pacman)
            run sudo paccache -rk1 -c "${path[pacman]}" && run sudo paccache -ruk0 -c "${path[pacman]}"
            ;;
        docker) run docker builder prune -af && run docker image prune -af && remove_docker_networks ;;
        *) run find "${path[$1]:?}" -mindepth 1 -delete ;;
    esac
}

scan() {
    local id bytes
    for id in "${ids[@]}"; do
        bytes=$(size_of "$id")
        [[ ${bytes:-0} -gt 0 || ($id == docker && -n $(docker_unused_networks)) ]] || continue
        printf '%s\t%s\t%s\n' "$id" "${bytes:-0}" "$(needs_sudo "$id" && echo 1 || echo 0)"
    done
}

total_of() {
    local id sum=0 bytes
    for id in "$@"; do
        bytes=$(size_of "$id")
        sum=$((sum + ${bytes:-0}))
    done
    echo "$sum"
}

clean() {
    local picked=("$@") id password=0 failed=0 before after
    if ((${#picked[@]} == 0)); then
        echo "Nothing chosen to clean." >&2
        return 2
    fi
    for id in "${picked[@]}"; do
        known "$id" || {
            echo "Unknown cache: $id" >&2
            return 2
        }
    done

    echo -e "${COLOR_GREEN}These caches will be emptied:${COLOR_RESET}"
    for id in "${picked[@]}"; do
        printf '  • %-40s %8s' "${label[$id]}" "$(human "$(size_of "$id")")"
        if needs_sudo "$id"; then
            password=1
            printf ' (needs your password)'
        fi
        echo
    done
    echo ""
    echo -e "${COLOR_GREY}Caches are rebuilt or downloaded again when something needs them. Nothing else is touched.${COLOR_RESET}"
    echo ""

    if [[ -z ${UMMITOS_DRY_RUN:-} ]]; then
        read -rp "Press Enter to clean, Ctrl+C to cancel. " || return 1
        if ((password)); then
            echo -e "${COLOR_GREY}sudo asks for your password below. This window reads it, not the desktop shell.${COLOR_RESET}"
            sudo -v || {
                print_status FAILED "sudo did not accept the password; nothing was cleaned"
                read -rp "Press Enter to close..."
                return 1
            }
        fi
    fi

    before=$(total_of "${picked[@]}")
    for id in "${picked[@]}"; do
        echo -e "[${COLOR_GREEN} RUNNING ${COLOR_RESET}] ${label[$id]}"
        clean_one "$id" || {
            failed=1
            print_status FAILED "${label[$id]}"
        }
    done
    after=$(total_of "${picked[@]}")

    echo ""
    if [[ -n ${UMMITOS_DRY_RUN:-} ]]; then
        echo "Dry run: nothing was removed."
        return 0
    fi
    if ((failed)); then
        print_status FAILED "Some caches were not cleaned; see the output above"
        say Cache "Cache cleaning did not finish" "Something failed; see the terminal." critical
    else
        print_status SUCCESS "Freed $(human $((before - after)))"
        say Cache "Caches cleaned" "Freed $(human $((before - after)))."
    fi
    echo -e "${COLOR_GREY}The Cache page checks again when this window closes.${COLOR_RESET}"
    read -rp "Press Enter to close..."
    return "$failed"
}

case ${1:-} in
    scan) scan ;;
    ids) printf '%s\n' "${ids[@]}" ;;
    clean)
        shift
        clean "$@"
        ;;
    *)
        echo "usage: cache.sh scan | ids | clean ID..." >&2
        exit 2
        ;;
esac
