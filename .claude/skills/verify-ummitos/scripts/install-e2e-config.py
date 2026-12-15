#!/usr/bin/env python3
import json, os, shutil, subprocess, sys

PASSWORD = "ummitos-test"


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
out = sys.argv[1]
os.makedirs(out, exist_ok=True)
raw = "https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/install/archinstall/"
cfg["custom_commands"] = [c.replace(raw, "http://10.0.2.2:8000/") for c in cfg["custom_commands"]]
for f in ("first-boot.sh", "ummitos-first-boot.service", "install.sh", "luks-disk.sh", "luks-grub.sh", "gen-standard-config.py"):
    shutil.copy(os.path.join(root, "install/archinstall", f), os.path.join(out, f))
for f in ("packages_main", "packages_gpu", "packages_laptop"):
    shutil.copy(os.path.join(root, "install", f), os.path.join(out, f))
repo = os.path.join(out, "UmmItOS.git")
shutil.rmtree(repo, ignore_errors=True)
subprocess.check_call(["git", "clone", "--bare", "--quiet", root, repo])
subprocess.check_call(["git", "--git-dir", repo, "branch", "-f", "e2e", subprocess.check_output(["git", "-C", root, "rev-parse", "HEAD"]).decode().strip()])
conf = "UMMITOS_REPO=git://10.0.2.2:9418/UmmItOS.git\\nUMMITOS_REF=e2e\\n" + ("" if os.environ.get("E2E_REAL") else "UMMITOS_DRY_RUN=1\\n")
cfg["custom_commands"].insert(2, "printf '%b' '" + conf + "' > /etc/ummitos-first-boot.conf")
serial = ("sed -i '/^GRUB_CMDLINE_LINUX=/ s/\\\"$/ console=tty0 console=ttyS0,115200\\\"/' /etc/default/grub && grub-mkconfig -o /boot/grub/grub.cfg")
tty1 = ("mkdir -p /etc/systemd/system/ummitos-first-boot.service.d && printf '[Service]\\nExecStart=\\nExecStart=/usr/bin/bash -o pipefail -c \"/usr/local/bin/ummitos-first-boot 2>&1 | tee /dev/tty1\"\\n' > /etc/systemd/system/ummitos-first-boot.service.d/tty1.conf")
idx = len(cfg["custom_commands"]) if luks else 3
cfg["custom_commands"].insert(idx, serial)
cfg["custom_commands"].insert(idx + 1, tty1)
h = subprocess.check_output(["openssl", "passwd", "-6", PASSWORD]).decode().strip()
json.dump(cfg, open(os.path.join(out, "config-luks.json" if luks else "config.json"), "w"), indent=2)
json.dump({"users": [{"sudo": True, "username": "ummitos", "enc_password": h}], "root_enc_password": h}, open(os.path.join(out, "creds.json"), "w"), indent=2)
