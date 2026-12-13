#!/usr/bin/env python3
import getpass, json, os, re, stat, subprocess, sys, uuid


def fail(msg):
    print(f"gen-standard-config: {msg}", file=sys.stderr)
    sys.exit(1)


def size(unit, value):
    return {"sector_size": {"unit": "B", "value": 512}, "unit": unit, "value": value}


def part(mount, fs, flags, start, length, obj):
    return {"btrfs": [], "dev_path": None, "flags": flags, "fs_type": fs, "size": length, "mount_options": [],
            "mountpoint": mount, "obj_id": obj, "start": start, "status": "create", "type": "primary"}


def ask(prompt):
    try:
        return input(prompt)
    except EOFError:
        fail("unexpected end of input, nothing was changed")


def check_disk(disk):
    try:
        mode = os.stat(disk).st_mode
    except OSError:
        fail(f"{disk} is not a disk, nothing was changed")
    if not stat.S_ISBLK(mode):
        fail(f"{disk} is not a disk, nothing was changed")


if len(sys.argv) != 3:
    print("usage: gen-standard-config.py <template-config.json> <output-dir>", file=sys.stderr)
    sys.exit(2)
try:
    with open(sys.argv[1]) as f:
        cfg = json.load(f)
except (OSError, ValueError) as e:
    fail(f"cannot read template config: {e}")
if not isinstance(cfg, dict):
    fail("template config is not a JSON object")

disk = os.environ.get("UMMITOS_DISK", "").strip()
if disk:
    check_disk(disk)
else:
    try:
        listing = subprocess.run(["lsblk", "-dpno", "NAME,SIZE,MODEL"], capture_output=True, text=True, check=True).stdout
    except (OSError, subprocess.CalledProcessError):
        fail("cannot list block devices with lsblk, nothing was changed")
    for line in listing.splitlines():
        if line and not re.match(r"/dev/(loop|sr|zram)", line):
            print(line)
    disk = ask("Disk to wipe (for example /dev/sda): ").strip()
    check_disk(disk)
    if ask(f"Everything on {disk} will be erased. Type the disk name again to go on: ").strip() != disk:
        fail("Names differ, nothing was changed.")

user = os.environ.get("UMMITOS_USER", "").strip() or (ask("Username [ummitos]: ").strip() or "ummitos")
if not re.fullmatch(r"[a-z_][a-z0-9_-]*", user):
    fail(f"invalid username {user!r}, nothing was changed")

password = os.environ.get("UMMITOS_PASS", "")
if not password:
    try:
        password = getpass.getpass("Password: ")
        again_pass = getpass.getpass("Password again: ")
    except EOFError:
        fail("unexpected end of input, nothing was changed")
    if password != again_pass:
        fail("Passwords differ, nothing was changed.")
if not password:
    fail("password must not be empty, nothing was changed")
try:
    hashed = subprocess.run(["openssl", "passwd", "-6", "-stdin"], input=password + "\n", capture_output=True, text=True)
except OSError:
    fail("openssl not found, nothing was changed")
if hashed.returncode != 0 or not hashed.stdout.strip():
    fail("openssl passwd failed, nothing was changed")
h = hashed.stdout.strip()

base = os.environ.get("UMMITOS_BASE", "").strip()
if base:
    raw = "https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/install/archinstall/"
    cfg["custom_commands"] = [c.replace(raw, base.rstrip("/") + "/") for c in cfg.get("custom_commands", [])]

try:
    with open(disk, "rb") as fh:
        disk_bytes = os.lseek(fh.fileno(), 0, os.SEEK_END)
except OSError as e:
    fail(f"cannot size {disk}: {e}")
root_mib = disk_bytes // (1024 * 1024) - 514
if root_mib < 1024:
    fail(f"{disk} is too small for a Standard install, nothing was changed")

cfg["disk_config"] = {"config_type": "default_layout", "device_modifications": [{"device": disk, "wipe": True, "partitions": [
    part("/boot", "fat32", ["boot", "esp"], size("MiB", 1), size("MiB", 512), str(uuid.uuid4())),
    part("/", "ext4", [], size("MiB", 513), size("MiB", root_mib), str(uuid.uuid4()))]}]}
creds = {"users": [{"sudo": True, "username": user, "enc_password": h}], "root_enc_password": h}

out = sys.argv[2]
config_path = os.path.join(out, "config.json")
creds_path = os.path.join(out, "creds.json")
created = not os.path.isdir(out)
try:
    os.makedirs(out, exist_ok=True)
    with open(config_path, "w") as f:
        json.dump(cfg, f, indent=2)
    fd = os.open(creds_path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(creds, f, indent=2)
    os.chmod(creds_path, 0o600)
except OSError as e:
    for p in (config_path, creds_path):
        try:
            os.unlink(p)
        except OSError:
            pass
    if created:
        try:
            os.rmdir(out)
        except OSError:
            pass
    fail(f"cannot write generated config: {e}")
print(f"disk: {disk}")
print(f"user: {user}")
print(f"config: {config_path}")
print(f"creds: {creds_path}")
