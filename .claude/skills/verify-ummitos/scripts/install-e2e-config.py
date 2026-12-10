#!/usr/bin/env python3
# Test-only half of the install config: the shipped config.json plus a disk, a user and a password, written to a folder the VM can fetch.
# usage: install-e2e-config.py <outdir>      (the test user is ummitos, so the prompt reads ummitos@arch)
import json, os, subprocess, sys

PASSWORD = "ummitos-test"  # a throwaway VM, never a real machine


def size(unit, value):
    return {"sector_size": {"unit": "B", "value": 512}, "unit": unit, "value": value}


def part(mount, fs, flags, start, length, obj):
    return {"btrfs": [], "dev_path": None, "flags": flags, "fs_type": fs, "size": length, "mount_options": [],
            "mountpoint": mount, "obj_id": obj, "start": start, "status": "create", "type": "primary"}


root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../..")
cfg = json.load(open(os.path.join(root, "install/archinstall/config.json")))
cfg["disk_config"] = {"config_type": "default_layout", "device_modifications": [{"device": "/dev/vda", "wipe": True, "partitions": [
    part("/boot", "fat32", ["boot", "esp"], size("MiB", 1), size("MiB", 512), "2c3fa2d5-2c79-4fab-86ec-22d0ea1543c0"),
    part("/", "ext4", [], size("MiB", 513), size("GiB", 20), "3e7018a0-363b-4d05-ab83-8e82d13db208")]}]}
# A Taiwan mirror, like install-vm.sh mirrors: a random one failed a run that had nothing wrong with the config.
cfg["mirror_config"] = {"mirror_regions": {"Taiwan": ["https://free.nchc.org.tw/arch/$repo/os/$arch"]}}
h = subprocess.check_output(["openssl", "passwd", "-6", PASSWORD]).decode().strip()
out = sys.argv[1]
os.makedirs(out, exist_ok=True)
json.dump(cfg, open(os.path.join(out, "config.json"), "w"), indent=2)
json.dump({"users": [{"sudo": True, "username": "ummitos", "enc_password": h}], "root_enc_password": h}, open(os.path.join(out, "creds.json"), "w"), indent=2)
