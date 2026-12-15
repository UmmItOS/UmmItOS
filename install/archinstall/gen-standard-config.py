#!/usr/bin/env python3
import configparser, getpass, json, os, re, stat, subprocess, sys, urllib.request, uuid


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


def has_amdgpu():
    if os.path.isdir("/sys/module/amdgpu"):
        return True
    try:
        out = subprocess.run(["lspci", "-nn"], capture_output=True, text=True, check=True).stdout
    except (OSError, subprocess.CalledProcessError):
        return False
    return any(re.search(r"(VGA|3D|Display).*\[1002:", line) for line in out.splitlines())


def is_laptop():
    if os.path.exists("/sys/class/power_supply/BAT0/capacity"):
        return True
    try:
        with open("/sys/class/dmi/id/chassis_type") as f:
            return f.read().strip() in {"8", "9", "10", "11", "14", "31", "32"}
    except OSError:
        return False


def read_package_list(path):
    try:
        with open(path) as f:
            lines = f.read().splitlines()
    except OSError as e:
        fail(f"cannot read package list {path}: {e}")
    names = []
    multilib = False
    for line in lines:
        entry = line.strip()
        if not entry or entry.startswith("#"):
            continue
        repo, sep, name = entry.partition("/")
        if sep and repo == "aur":
            continue
        if not sep:
            name = repo
        if sep and repo == "multilib":
            multilib = True
        names.append(name)
    return names, multilib


def merge_packages(cfg, lists):
    packages = list(cfg.get("packages") or [])
    multilib = False
    for path, enabled in lists:
        if path is None or not enabled:
            continue
        names, multi = read_package_list(path)
        multilib = multilib or multi
        for name in names:
            if name not in packages:
                packages.append(name)
    cfg["packages"] = packages
    if multilib:
        mirror_cfg = dict(cfg.get("mirror_config") or {})
        repos = list(mirror_cfg.get("optional_repositories") or [])
        if "multilib" not in repos:
            repos.append("multilib")
        mirror_cfg["optional_repositories"] = repos
        cfg["mirror_config"] = mirror_cfg


def pin_first_boot_ref(cfg):
    cmds = cfg.get("custom_commands") or []
    if any("printf" in c and c.rstrip().endswith("> /etc/ummitos-first-boot.conf") for c in cmds):
        return
    repo = None
    for c in cmds:
        m = re.search(r"https://raw\.githubusercontent\.com/([^/\s]+)/([^/\s]+)/", c)
        if m:
            repo = f"https://github.com/{m.group(1)}/{m.group(2)}"
            break
    if repo is None:
        repo = "https://github.com/UmmItOS/UmmItOS"
    try:
        api = repo.replace("https://github.com/", "https://api.github.com/repos/") + "/commits/HEAD"
        req = urllib.request.Request(api, headers={"Accept": "application/vnd.github+json", "User-Agent": "gen-standard-config"})
        with urllib.request.urlopen(req, timeout=15) as r:
            ref = json.load(r)["sha"]
    except Exception:
        fail("cannot resolve the repository HEAD for the first-boot pin, nothing was changed")
    if not re.fullmatch(r"[0-9a-f]{40}", ref):
        fail("cannot resolve the repository HEAD for the first-boot pin, nothing was changed")
    pin = f"printf 'UMMITOS_REPO=%s\\nUMMITOS_REF=%s\\n' '{repo}' '{ref}' > /etc/ummitos-first-boot.conf"
    for i, c in enumerate(cmds):
        if "systemctl enable ummitos-first-boot.service" in c:
            cmds.insert(i, pin)
            cfg["custom_commands"] = cmds
            return
    fail("template has no first-boot enable command to pin, nothing was changed")


def _decode_iwd_ssid(name):
    stem = name[:-4] if name.endswith(".psk") else name[:-5]
    if stem.startswith("="):
        try:
            ssid = bytes.fromhex(stem[1:]).decode("utf-8")
        except (ValueError, UnicodeDecodeError):
            return None
    else:
        ssid = stem
    if not ssid or any(c in ssid for c in "\r\n\0"):
        return None
    return ssid


def _escape_keyfile(val):
    return val.replace("\\", "\\\\")


def copy_wifi(src="/var/lib/iwd", dst="/mnt/etc/NetworkManager/system-connections"):
    if not os.path.isdir(src) or not os.path.isdir(os.path.dirname(dst)):
        return 0
    files = [f for f in sorted(os.listdir(src)) if (f.endswith(".psk") or f.endswith(".open")) and os.path.isfile(os.path.join(src, f))]
    if not files:
        return 0
    os.makedirs(dst, exist_ok=True)
    used = set(os.listdir(dst))
    copied = 0
    for name in files:
        ssid = _decode_iwd_ssid(name)
        if not ssid:
            continue
        cp = configparser.RawConfigParser(interpolation=None)
        cp.optionxform = str
        try:
            with open(os.path.join(src, name), encoding="utf-8") as f:
                cp.read_file(f)
        except (OSError, configparser.Error, UnicodeDecodeError):
            continue
        autoconnect = "false" if cp.get("Settings", "AutoConnect", fallback="").strip().lower() == "false" else "true"
        security = ""
        if name.endswith(".psk"):
            psk = cp.get("Security", "Passphrase", fallback="") or cp.get("Security", "PreSharedKey", fallback="")
            if not psk or any(c in psk for c in "\r\n\0"):
                continue
            security = f"\n[wifi-security]\nkey-mgmt=wpa-psk\npsk={_escape_keyfile(psk)}\n"
        base_name = re.sub(r"[^A-Za-z0-9._-]+", "_", ssid).strip("._") or "wifi"
        fname = f"{base_name}.nmconnection"
        n = 2
        while fname in used:
            fname = f"{base_name}-{n}.nmconnection"
            n += 1
        used.add(fname)
        escaped_ssid = _escape_keyfile(ssid)
        body = (
            f"[connection]\nid={escaped_ssid}\nuuid={uuid.uuid4()}\ntype=wifi\nautoconnect={autoconnect}\n\n"
            f"[wifi]\nmode=infrastructure\nssid={escaped_ssid}\n"
            f"{security}\n"
            "[ipv4]\nmethod=auto\n\n"
            "[ipv6]\naddr-gen-mode=default\nmethod=auto\n"
        )
        out_path = os.path.join(dst, fname)
        fd = os.open(out_path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(body)
        os.chmod(out_path, 0o600)
        copied += 1
    if copied:
        print(f"==> Copied {copied} Wi-Fi network(s) from {src} to NetworkManager")
    return copied


if sys.argv[1:2] == ["--copy-wifi"]:
    copy_wifi(*sys.argv[2:4])
    sys.exit(0)

if len(sys.argv) < 3:
    print("usage: gen-standard-config.py <template-config.json> <output-dir> [packages_main [packages_gpu [packages_laptop]]]", file=sys.stderr)
    sys.exit(2)
try:
    with open(sys.argv[1]) as f:
        cfg = json.load(f)
except (OSError, ValueError) as e:
    fail(f"cannot read template config: {e}")
if not isinstance(cfg, dict):
    fail("template config is not a JSON object")

if len(sys.argv) > 3:
    merge_packages(cfg, [
        (sys.argv[3], True),
        (sys.argv[4] if len(sys.argv) > 4 else None, has_amdgpu()),
        (sys.argv[5] if len(sys.argv) > 5 else None, is_laptop()),
    ])
pin_first_boot_ref(cfg)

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

if cfg.get("disk_config", {}).get("config_type") != "pre_mounted_config":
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
