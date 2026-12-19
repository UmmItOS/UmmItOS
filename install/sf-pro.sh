#!/usr/bin/env bash
# Install Apple's SF Pro for every user, the login screen included. Apple's disk image is
# downloaded here, so no font file is in this repo (the font licence does not allow that).
set -euo pipefail

URL=https://devimages-cdn.apple.com/design/resources/download/SF-Pro.dmg
SHA256=5b916588257c288c3b3c84a913de8d5268a96e9a6a098a1f8d916042874605c6
DEST=${UMMITOS_FONT_DIR:-/usr/share/fonts/SF-Pro}

if [[ -f $DEST/SF-Pro-Text-Regular.otf ]]; then
	echo ':: SF Pro is already installed. Skipping.'
	exit 0
fi

for tool in curl 7z sha256sum fc-cache; do
	command -v "$tool" > /dev/null || { echo "missing: $tool (install its package: 7z comes from 7zip, fc-cache from fontconfig)" >&2; exit 1; }
done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

echo ':: Downloading SF Pro from Apple...'
curl -fsSL --retry 2 -o SF-Pro.dmg "$URL"
echo "$SHA256  SF-Pro.dmg" | sha256sum -c --quiet - \
	|| { echo ':: SF Pro differs from the pinned SHA256: Apple changed the file. Check it, then update SHA256 in install/sf-pro.sh.' >&2; exit 1; }

# The same unpacking the AUR package uses: a disk image holds a package, which holds a payload.
7z x -y SF-Pro.dmg > /dev/null
7z x -y SFProFonts.pkg > /dev/null
7z x -y SFProFontsPackage.pkg/Payload > /dev/null
7z x -y 'Payload~' > /dev/null

mapfile -t fonts < <(find . -path '*/Library/Fonts/*' -type f \( -name '*.otf' -o -name '*.ttf' \))
((${#fonts[@]})) || { echo ':: No fonts found in the disk image.' >&2; exit 1; }

# Stage first, then move the folder into place: an interrupted copy never looks installed.
stage=$DEST.new
sudo rm -rf "$stage"
sudo install -d -m 755 "$stage"
sudo install -m 644 "${fonts[@]}" "$stage"/
sudo rm -rf "$DEST"
sudo mv "$stage" "$DEST"
sudo fc-cache -f "$DEST"
echo ":: Installed ${#fonts[@]} SF Pro files to $DEST."
