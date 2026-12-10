#!/usr/bin/env python3
# Test-only half of the install config: the shipped config.json plus a disk, a user and a password, written to a folder the VM can fetch.
# usage: install-e2e-config.py <outdir> [luks]      (the test user is ummitos, so the prompt reads ummitos@arch)
# luks writes config-luks.json for install.sh's full-encryption choice: the disk is made by luks-disk.sh, so it keeps its pre-mounted disk config.
# The first-boot files and a git copy of HEAD are served from <outdir> too, so the VM tests this checkout and not master:
# commit first, since only HEAD is copied. E2E_REAL=1 runs the real installer at first boot; otherwise it is a dry run.
import json, os, shutil, subprocess, sys

PASSWORD = "ummitos-test"  # a throwaway VM, never a real machine


def size(unit, value):
    return {"sector_size": {"unit": "B", "value": 512}, "unit": unit, "value": value}


def part(mount, fs, flags, start, length, obj):
    return {"btrfs": [], "dev_path": None, "flags": flags, "fs_type": fs, "size": length, "mount_options": [],
            "mountpoint": mount, "obj_id": obj, "start": start, "status": "create", "type": "primary"}


root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../..")
luks = sys.argv[2:] == ["luks"]
cfg = json.load(open(os.path.join(root, "install/archinstall/config-luks.json" if luks else "install/archinstall/config.json")))
if not luks:
    cfg["disk_config"] = {"config_type": "default_layout", "device_modifications": [{"device": "/dev/vda", "wipe": True, "partitions": [
    part("/boot", "fat32", ["boot", "esp"], size("MiB", 1), size("MiB", 512), "2c3fa2d5-2c79-4fab-86ec-22d0ea1543c0"),
    part("/", "ext4", [], size("MiB", 513), size("GiB", 20), "3e7018a0-363b-4d05-ab83-8e82d13db208")]}]}
# No mirror_config: archinstall then keeps the ISO's list, which install-vm.sh mirrors ranked by speed.
out = sys.argv[1]
os.makedirs(out, exist_ok=True)
raw = "https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/install/archinstall/"
cfg["custom_commands"] = [c.replace(raw, "http://10.0.2.2:8000/") for c in cfg["custom_commands"]]
for f in ("first-boot.sh", "ummitos-first-boot.service", "install.sh", "luks-disk.sh", "luks-grub.sh"):
    shutil.copy(os.path.join(root, "install/archinstall", f), os.path.join(out, f))
repo = os.path.join(out, "UmmItOS.git")
shutil.rmtree(repo, ignore_errors=True)
subprocess.check_call(["git", "clone", "--bare", "--quiet", root, repo])
subprocess.check_call(["git", "--git-dir", repo, "branch", "-f", "e2e", subprocess.check_output(["git", "-C", root, "rev-parse", "HEAD"]).decode().strip()])
conf = "UMMITOS_REPO=git://10.0.2.2:9418/UmmItOS.git\\nUMMITOS_REF=e2e\\n" + ("" if os.environ.get("E2E_REAL") else "UMMITOS_DRY_RUN=1\\n")
cfg["custom_commands"].insert(2, "printf '%b' '" + conf + "' > /etc/ummitos-first-boot.conf")
# The first boot prints its progress on the serial console, which vm.sh log follows.
serial = ("sed -i '/^GRUB_CMDLINE_LINUX=/ s/\\\"$/ console=tty0 console=ttyS0,115200\\\"/' /etc/default/grub && grub-mkconfig -o /boot/grub/grub.cfg")
# luks: grub is only installed by luks-grub.sh, at the end, so this edit must come after it.
cfg["custom_commands"].insert(len(cfg["custom_commands"]) if luks else 3, serial)
h = subprocess.check_output(["openssl", "passwd", "-6", PASSWORD]).decode().strip()
json.dump(cfg, open(os.path.join(out, "config-luks.json" if luks else "config.json"), "w"), indent=2)
json.dump({"users": [{"sudo": True, "username": "ummitos", "enc_password": h}], "root_enc_password": h}, open(os.path.join(out, "creds.json"), "w"), indent=2)
