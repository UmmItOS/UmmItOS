#!/usr/bin/env bash

fmt=${1,,}
shift
case $fmt in
    png) coder=PNG ;;
    jpg) coder=JPEG ;;
    webp) coder=WEBP ;;
    avif) coder=AVIF ;;
    gif) coder=GIF ;;
    bmp) coder=BMP ;;
    tiff) coder=TIFF ;;
    ico) coder=ICO ;;
    *)
        echo "unknown format: $fmt" >&2
        exit 2
        ;;
esac

downloads=$(xdg-user-dir DOWNLOAD 2> /dev/null)
[[ -d $downloads ]] || downloads=$HOME/Downloads
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fail() {
    printf 'fail\t%s\t%s\n' "$1" "$2"
}

for src in "$@"; do
    case $src in
        http://* | https://*)
            name=${src%%[?#]*}
            name=${name##*/}
            [[ $name =~ ^[[:alnum:]._-]+$ ]] || name=picture
            in=$tmp/$name
            if ! curl -fsSL --proto =http,https --max-time 60 --max-filesize 104857600 -o "$in" -- "$src"; then
                fail "$src" "The download failed."
                continue
            fi
            dir=$downloads
            ;;
        /*)
            in=$src
            name=${src##*/}
            dir=${src%/*}
            ;;
        *)
            fail "$src" "It is not a file."
            continue
            ;;
    esac

    if [[ ! -f $in ]]; then
        fail "$src" "The file is gone."
        continue
    fi
    case $(file -b --mime-type -- "$in") in
        image/png) kind=PNG ;;
        image/jpeg) kind=JPEG ;;
        image/webp) kind=WEBP ;;
        image/avif) kind=AVIF ;;
        image/heic | image/heif) kind=HEIC ;;
        image/gif) kind=GIF ;;
        image/bmp | image/x-ms-bmp) kind=BMP ;;
        image/tiff) kind=TIFF ;;
        image/vnd.microsoft.icon | image/x-icon) kind=ICO ;;
        image/jxl) kind=JXL ;;
        *)
            fail "$src" "It is not a picture."
            continue
            ;;
    esac
    [[ -w $dir ]] || dir=$downloads

    base=${name%.*}
    [[ -n $base ]] || base=picture
    out=$dir/$base.$fmt
    n=1
    while [[ -e $out || -L $out ]]; do
        out=$dir/$base-$n.$fmt
        ((n++))
    done

    opts=()
    frames=$tmp/+source
    if ! ln -sfn -- "$in" "$frames"; then
        fail "$src" "The file could not be read."
        continue
    fi
    [[ $fmt == gif || $fmt == webp ]] || frames+="[0]"
    case $fmt in
        jpg) opts=(-background white -alpha remove -alpha off -quality 90) ;;
        ico) opts=(-resize '256x256>') ;;
    esac

    if err=$(magick -limit memory 512MiB -limit disk 2GiB -limit time 120 "$kind:$frames" "${opts[@]}" "$coder:${out//%/%%}" 2>&1); then
        printf 'ok\t%s\t%s\n' "$src" "$out"
    else
        rm -f "$out"
        fail "$src" "${err##*$'\n'}"
    fi
done
