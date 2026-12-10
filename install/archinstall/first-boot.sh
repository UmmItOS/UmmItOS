#!/usr/bin/env bash
# Runs once at the first boot after archinstall (as root, from ummitos-first-boot.service) and installs UmmItOS as the first user.
# Settings come from /etc/ummitos-first-boot.conf when it exists (the VM test points them at the host).
set -euo pipefail

UMMITOS_REPO=https://github.com/UmmItOS/UmmItOS
# latest is the newest vX.Y.Z release tag; anything else is a branch or tag to clone as it is.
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

# The installer calls sudo on every step and nobody is there to type a password; the rule only lives while this runs.
# The unit also removes it after a crash or a power cut (ExecStopPost).
trap 'rm -f "$rule"' EXIT

main() {
	local user home dir depth=() tries ref
	user=$(getent passwd 1000 | cut -d: -f1)
	[[ -n $user ]] || { echo "no user with uid 1000 to install for"; return 1; }
	home=$(getent passwd "$user" | cut -d: -f6)
	dir=$home/UmmItOS

	for tries in {1..60}; do
		curl -fsI -m 5 https://archlinux.org > /dev/null && break
		((tries < 60)) || { echo "no network after 5 minutes"; return 1; }
		sleep 5
	done

	# main runs inside an if, where set -e is off, so each step that must work says so itself.
	printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$user" > "$rule" || return 1
	chmod 440 "$rule" || return 1
	visudo -cf "$rule" > /dev/null || return 1

	if [[ ! -d $dir/.git ]]; then
		((UMMITOS_DEPTH > 0)) && depth=(--depth "$UMMITOS_DEPTH" --shallow-submodules)
		ref=$UMMITOS_REF
		if [[ $ref == latest ]]; then
			# The same filter as script/misc/release.sh, which does not exist before the clone.
			ref=$(git ls-remote --tags --refs "$UMMITOS_REPO" | sed 's|.*refs/tags/||' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -n1)
			[[ -n $ref ]] || { echo "no release tag in $UMMITOS_REPO"; return 1; }
		fi
		runuser -u "$user" -- git clone --branch "$ref" --recurse-submodules "${depth[@]}" "$UMMITOS_REPO" "$dir" || return 1
	fi

	# TERM=dumb: there is no terminal, and the installer's colour setup asks tput for one.
	runuser -u "$user" -- env HOME="$home" USER="$user" LOGNAME="$user" TERM=dumb UMMITOS_UNATTENDED=1 \
		${UMMITOS_DRY_RUN:+UMMITOS_DRY_RUN=1} bash -c 'cd "$1" && exec ./install-menu.sh' _ "$dir" || return 1
}

{
	echo "== $(date -Is) first boot install"
	if main; then
		install -d /var/lib/ummitos
		touch "$done_mark"
		rm -f "$issue"
		systemctl disable ummitos-first-boot.service
		echo "== done; rebooting into the login screen"
		systemctl --no-block reboot
	else
		# Shown above the login prompt, so a failed install is not a silent half-system.
		install -d "${issue%/*}"
		printf 'UmmItOS did not finish installing. Log: %s\nTry again: sudo systemctl start ummitos-first-boot\n\n' "$log" > "$issue"
		exit 1
	fi
} 2>&1 | tee -a "$log"
