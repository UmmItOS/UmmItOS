// The archinstall config UmmItOS ships: only keys the pinned archinstall reads, and nothing that belongs to one person or one disk.
// Checks config.json and config-luks.json (full encryption: its disk is made by luks-disk.sh, so it holds a pre-mounted disk_config and no bootloader of its own).
// Usage: node check-archinstall-config.mjs [path to config.json]
import { existsSync, readFileSync } from "node:fs"
import { fileURLToPath } from "node:url"
import { dirname, join } from "node:path"
import assert from "node:assert/strict"

const root = join(dirname(fileURLToPath(import.meta.url)), "../../../..")
const path = process.argv[2] ?? join(root, "install/archinstall/config.json")
const cfg = JSON.parse(readFileSync(path, "utf8"))
const luksCfg = JSON.parse(readFileSync(join(root, "install/archinstall/config-luks.json"), "utf8"))

// Every key ArchConfigHandler reads in archinstall 4.5 (archinstall/lib/args.py, from_config); install-vm.sh pins that ISO.
const read = new Set(["version", "script", "archinstall-language", "locale_config", "disk_config", "disk_encryption", "encryption_password",
    "profile_config", "mirror_config", "additional-repositories", "network_config", "bootloader_config", "bootloader", "uki", "audio_config",
    "app_config", "auth_config", "hostname", "kernels", "firmware_optdeps", "ntp", "packages", "pacman_config", "parallel_downloads", "swap",
    "timezone", "services", "!root-password", "root_enc_password", "!users", "users", "custom_commands"])
// A key archinstall reads silently, so a typo would do nothing: the ones a user must choose or that hold secrets stay out of the public file.
const private_ = ["disk_config", "disk_encryption", "encryption_password", "!root-password", "root_enc_password", "!users", "users", "auth_config"]

function check(cfg, luks) {
for (const k of Object.keys(cfg)) {
    assert(read.has(k), `"${k}" is not read by archinstall 4.5, so it would be ignored`)
    const mounted = luks && k === "disk_config" && cfg.disk_config.config_type === "pre_mounted_config" && cfg.disk_config.mountpoint === "/mnt"
    assert(mounted || !private_.includes(k), `"${k}" is for the person installing, not for the shared file`)
}
assert.equal(cfg.hostname, "arch", "the prompt is ummitos@arch")
assert.equal(cfg.version, "4.5", "the config is checked against the ISO that install-vm.sh pins")
assert(luks ? cfg.bootloader_config?.bootloader === "No bootloader" : ["Systemd-boot", "Grub", "Limine", "Efistub"].includes(cfg.bootloader_config?.bootloader), "bootloader")
assert(Array.isArray(cfg.packages) && cfg.packages.every((p) => /^[a-z0-9][a-z0-9@._+-]*$/.test(p)), "packages are plain names")
// custom_commands run as root in the new system: https only, and every file they download must be one this repo ships at that path.
const rawBase = "https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/"
for (const c of cfg.custom_commands ?? []) {
    assert(!/http:\/\//.test(c), "a downloaded command must use https")
    for (const [, rel] of c.matchAll(new RegExp(rawBase.replace(/[.]/g, "\\.") + "(\\S+)", "g"))) {
        assert(existsSync(join(root, rel)), `${rel} is downloaded by custom_commands but is not in the repo`)
    }
}
}
check(cfg, false)
check(luksCfg, true)
// The two files share everything but the disk, the bootloader and the extra GRUB command, or one drifts from the other.
const strip = ({ bootloader_config, disk_config, custom_commands, ...rest }) => rest
assert.deepEqual(strip(luksCfg), strip(cfg), "config-luks.json differs from config.json in more than the disk and bootloader")
assert.deepEqual(luksCfg.custom_commands.slice(0, cfg.custom_commands.length), cfg.custom_commands, "config-luks.json starts with the same commands")
assert(luksCfg.custom_commands.at(-1).includes("luks-grub.sh"), "the last command installs GRUB with luks-grub.sh")
const cmds = (cfg.custom_commands ?? []).join("\n")
assert(cmds.includes("systemctl enable ummitos-first-boot.service"), "the first-boot unit is enabled")
const unit = readFileSync(join(root, "install/archinstall/ummitos-first-boot.service"), "utf8")
assert(/^ConditionPathExists=!\/var\/lib\/ummitos\/first-boot\.done$/m.test(unit), "the unit runs only until the done mark exists")
assert(/^ExecStopPost=\+.*rm -f \/etc\/sudoers\.d\/99-ummitos-first-boot$/m.test(unit), "the passwordless sudo rule is removed even when the run dies")
assert(/^TimeoutStartSec=infinity$/m.test(unit), "AUR builds take long, so no start timeout")
const script = readFileSync(join(root, "install/archinstall/first-boot.sh"), "utf8")
assert(script.includes("UMMITOS_UNATTENDED=1"), "the installer runs unattended")
assert(!/NOPASSWD/.test(cmds), "the sudo rule is made by first-boot.sh, which also removes it")
console.log("archinstall config: ok")
