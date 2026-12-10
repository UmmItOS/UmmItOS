// The archinstall config UmmItOS ships: only keys the pinned archinstall reads, and nothing that belongs to one person or one disk.
// Usage: node check-archinstall-config.mjs [path to config.json]
import { readFileSync } from "node:fs"
import { fileURLToPath } from "node:url"
import { dirname, join } from "node:path"
import assert from "node:assert/strict"

const root = join(dirname(fileURLToPath(import.meta.url)), "../../../..")
const path = process.argv[2] ?? join(root, "install/archinstall/config.json")
const cfg = JSON.parse(readFileSync(path, "utf8"))

// Every key ArchConfigHandler reads in archinstall 4.5 (archinstall/lib/args.py, from_config); install-vm.sh pins that ISO.
const read = new Set(["version", "script", "archinstall-language", "locale_config", "disk_config", "disk_encryption", "encryption_password",
    "profile_config", "mirror_config", "additional-repositories", "network_config", "bootloader_config", "bootloader", "uki", "audio_config",
    "app_config", "auth_config", "hostname", "kernels", "firmware_optdeps", "ntp", "packages", "pacman_config", "parallel_downloads", "swap",
    "timezone", "services", "!root-password", "root_enc_password", "!users", "users", "custom_commands"])
// A key archinstall reads silently, so a typo would do nothing: the ones a user must choose or that hold secrets stay out of the public file.
const private_ = ["disk_config", "disk_encryption", "encryption_password", "!root-password", "root_enc_password", "!users", "users", "auth_config"]

for (const k of Object.keys(cfg)) {
    assert(read.has(k), `"${k}" is not read by archinstall 4.5, so it would be ignored`)
    assert(!private_.includes(k), `"${k}" is for the person installing, not for the shared file`)
}
assert.equal(cfg.hostname, "arch", "the prompt is ummitos@arch")
assert.equal(cfg.version, "4.5", "the config is checked against the ISO that install-vm.sh pins")
assert(["Systemd-boot", "Grub", "Limine", "Efistub"].includes(cfg.bootloader_config?.bootloader), "bootloader")
assert(Array.isArray(cfg.packages) && cfg.packages.every((p) => /^[a-z0-9][a-z0-9@._+-]*$/.test(p)), "packages are plain names")
for (const c of cfg.custom_commands ?? []) assert(!/http:\/\//.test(c), "a downloaded command must use https")
console.log("archinstall config: ok")
