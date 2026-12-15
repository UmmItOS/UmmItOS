#!/usr/bin/env bash
set -euo pipefail
umask 077

UMMITOS_REPO=https://github.com/UmmItOS/UmmItOS
UMMITOS_REF=latest
UMMITOS_DEPTH=1
UMMITOS_DRY_RUN=
conf=/etc/ummitos-first-boot.conf
# shellcheck source=/dev/null
[[ -f $conf ]] && source "$conf"

rule=/etc/sudoers.d/99-ummitos-first-boot
done_mark=/var/lib/ummitos/first-boot.done
issue=/etc/issue.d/ummitos-first-boot.issue
log=/var/log/ummitos-first-boot.log

trap 'rm -f "$rule"' EXIT

main() {
	local user home dir depth=() tries ref
	user=$(getent passwd 1000 | cut -d: -f1)
	[[ -n $user ]] || { echo "no user with uid 1000 to install for"; return 1; }
	home=$(getent passwd "$user" | cut -d: -f6)
	dir=$home/UmmItOS

	echo "==> [1/4] Waiting for network (if on Wi-Fi, press Ctrl+Alt+F2 and run nmtui)..."
	for tries in {1..60}; do
		curl -fsI -m 5 https://archlinux.org > /dev/null && break
		((tries < 60)) || { echo "no network after 5 minutes"; return 1; }
		if ((tries == 1 || tries % 6 == 0)); then
			echo "    waiting for network ($tries/60, checking archlinux.org)..."
		fi
		sleep 5
	done

	if [[ ! -d $dir/.git ]]; then
		((UMMITOS_DEPTH > 0)) && depth=(--depth "$UMMITOS_DEPTH")
		ref=$UMMITOS_REF
		if [[ $ref == latest ]]; then
			ref=$(git ls-remote --tags --refs "$UMMITOS_REPO" | sed 's|.*refs/tags/||' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -n1)
			[[ -n $ref ]] || { echo "no release tag in $UMMITOS_REPO"; return 1; }
		fi
		echo "==> [2/4] Cloning UmmItOS ($ref) into $dir..."
		if [[ $ref =~ ^[0-9a-f]{40}$ ]]; then
			runuser -u "$user" -- git clone --progress "${depth[@]}" "$UMMITOS_REPO" "$dir" || return 1
			runuser -u "$user" -- git -C "$dir" fetch --progress --depth 1 origin "$ref" || runuser -u "$user" -- git -C "$dir" fetch --progress origin "$ref" || return 1
			runuser -u "$user" -- git -C "$dir" checkout FETCH_HEAD || return 1
		else
			runuser -u "$user" -- git clone --progress --branch "$ref" "${depth[@]}" "$UMMITOS_REPO" "$dir" || return 1
		fi
		echo "==> Initializing resources submodule..."
		runuser -u "$user" -- git -C "$dir" submodule update --init --progress configs/quickshell/resources || return 1
	fi

	if [[ $UMMITOS_REF =~ ^[0-9a-f]{40}$ && $(runuser -u "$user" -- git -C "$dir" rev-parse HEAD 2>/dev/null) != "$UMMITOS_REF" ]]; then
		echo "cloned commit is not the pinned $UMMITOS_REF"
		return 1
	fi

	printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$user" > "$rule" || return 1
	chmod 440 "$rule" || return 1
	visudo -cf "$rule" > /dev/null || return 1

	echo "==> [3/4] Running UmmItOS setup (packages, AUR builds, dotfiles, greeter)..."
	runuser -u "$user" -- env HOME="$home" USER="$user" LOGNAME="$user" TERM=dumb UMMITOS_UNATTENDED=1 \
		${UMMITOS_DRY_RUN:+UMMITOS_DRY_RUN=1} bash -c 'cd "$1" && exec ./install-menu.sh' _ "$dir" || return 1
}

targets=("$log")
if [[ -c /dev/tty1 && -w /dev/tty1 ]]; then
	targets+=(/dev/tty1)
fi
{
	echo "== $(date -Is) first boot install"
	if main; then
		install -d /var/lib/ummitos
		touch "$done_mark"
		rm -f "$issue"
		systemctl disable ummitos-first-boot.service
		echo "==> [4/4] Setup complete, rebooting into login screen..."
		echo "== done; rebooting into the login screen"
		systemctl --no-block reboot
	else
		install -d "${issue%/*}"
		printf 'UmmItOS did not finish installing. Log: %s\nTry again: sudo systemctl start ummitos-first-boot\n\n' "$log" > "$issue"
		echo "==> Setup stopped; read $log or press Ctrl+Alt+F2 to inspect."
		exit 1
	fi
} 2>&1 | tee -a "${targets[@]}"
