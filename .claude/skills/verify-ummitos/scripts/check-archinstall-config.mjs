import { existsSync, readFileSync } from "node:fs"
import { fileURLToPath } from "node:url"
import { dirname, join } from "node:path"
import assert from "node:assert/strict"
import { createHash } from "node:crypto"
import { execFileSync } from "node:child_process"

const root = join(dirname(fileURLToPath(import.meta.url)), "../../../..")
const path = process.argv[2] ?? join(root, "install/archinstall/config.json")
const cfg = JSON.parse(readFileSync(path, "utf8"))
const luksCfg = JSON.parse(readFileSync(join(root, "install/archinstall/config-luks.json"), "utf8"))

function sha256(rel) {
    return createHash("sha256").update(readFileSync(join(root, rel))).digest("hex")
}

const read = new Set(["version", "script", "archinstall-language", "locale_config", "disk_config", "disk_encryption", "encryption_password",
    "profile_config", "mirror_config", "additional-repositories", "network_config", "bootloader_config", "bootloader", "uki", "audio_config",
    "app_config", "auth_config", "hostname", "kernels", "firmware_optdeps", "ntp", "packages", "pacman_config", "parallel_downloads", "swap",
    "timezone", "services", "!root-password", "root_enc_password", "!users", "users", "custom_commands"])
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
const rawBase = "https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/"
for (const c of cfg.custom_commands ?? []) {
    assert(!/http:\/\//.test(c), "a downloaded command must use https")
    const rels = [...c.matchAll(new RegExp(rawBase.replace(/[.]/g, "\\.") + "(\\S+)", "g"))].map(([, rel]) => rel)
    for (const rel of rels) {
        assert(existsSync(join(root, rel)), `${rel} is downloaded by custom_commands but is not in the repo`)
        for (const hash of c.match(/[0-9a-f]{64}/g) ?? []) {
            assert.equal(hash, sha256(rel), `${rel} downloaded by custom_commands must match the sha256 embedded in the command`)
        }
    }
}
}
check(cfg, false)
check(luksCfg, true)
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
const installSh = readFileSync(join(root, "install/archinstall/install.sh"), "utf8")
const knownHashes = new Set(["first-boot.sh", "ummitos-first-boot.service", "luks-grub.sh", "luks-disk.sh", "gen-standard-config.py"].map((f) => sha256(`install/archinstall/${f}`)))
const noPipe = (text, name) => assert(!/\|\s*(?:sudo\s+)?(?:bash|sh)\b/.test(text) && !/<\(curl/.test(text), `${name} must not pipe curl into a shell`)
for (const c of [...(cfg.custom_commands ?? []), ...(luksCfg.custom_commands ?? [])]) {
    noPipe(c, "custom_commands")
}
noPipe(installSh, "install.sh")
for (const hash of [...(cfg.custom_commands ?? []), ...(luksCfg.custom_commands ?? []), installSh].join("\n").match(/[0-9a-f]{64}/g) ?? []) {
    assert(knownHashes.has(hash), "every embedded sha256 must match a file in install/archinstall")
}
assert(installSh.includes(sha256("install/archinstall/luks-disk.sh")), "install.sh verifies luks-disk.sh against its sha256 before running it")
const luksDisk = readFileSync(join(root, "install/archinstall/luks-disk.sh"), "utf8")
const ask = luksDisk.match(/^iter_time=[\s\S]*?^done$/m)
assert(ask && ask.index < luksDisk.indexOf("umount "), "luks-disk.sh asks for the LUKS --iter-time before it touches the disk")
const formats = luksDisk.match(/cryptsetup luksFormat .*/g)
assert(formats.length === 2 && formats.every((c) => c.includes('--iter-time "$iter_time"')), "both luksFormat calls use the --iter-time that was asked for")
const iterTime = (preset, input) => execFileSync("bash", ["-euc", `${ask[0].replaceAll(" < /dev/tty", "")}\nprintf %s "$iter_time"`],
    { input, encoding: "utf8", env: { PATH: process.env.PATH, ...(preset && { UMMITOS_LUKS_ITER_TIME: preset }) } }).split("\n").at(-1)
assert.equal(iterTime("", "5000\n"), "5000", "a missing --iter-time is asked for")
assert.equal(iterTime("", "\n"), "2000", "Enter keeps cryptsetup's own default")
assert.equal(iterTime("", "abc\n0\n-5\n100000\n3000\n"), "3000", "a bad --iter-time is asked for again")
assert.equal(iterTime("1000", ""), "1000", "a preset --iter-time is not asked for")
assert.equal(iterTime("2s", "4000\n"), "4000", "a bad preset is asked for")
assert.throws(() => iterTime("", ""), "no answer stops the install")
assert(installSh.includes(sha256("install/archinstall/gen-standard-config.py")), "install.sh verifies gen-standard-config.py against its sha256 before running it")
assert(installSh.includes("run_archinstall() {"), "install.sh defines a shared archinstall retry helper")
assert(installSh.includes('while ! archinstall "$@"'), "the retry helper forwards its arguments to archinstall and loops on failure")
assert(installSh.includes("reflector --protocol https --sort rate --latest 20 --save /etc/pacman.d/mirrorlist"), "a retry refreshes the mirrorlist with reflector first")
assert(!installSh.includes("exec archinstall"), "neither branch runs archinstall with exec directly, so a failure can offer a retry")
assert(installSh.includes("run_archinstall --silent --config"), "the standard branch runs archinstall silently with the generated config")
assert(installSh.includes('sed -i "s|https://raw.githubusercontent.com/UmmItOS/UmmItOS/master/install/archinstall/|$base/|g" "$tmpl"') && installSh.includes('run_archinstall --silent --skip-boot --config "$out/config.json" --creds "$out/creds.json"'), "the LUKS branch rewrites the config download prefix to $base and runs archinstall silently with the generated config and creds")
assert.equal(installSh.split('python3 "$gen" "$tmpl" "$out" "$main" "$gpu" "$laptop"').length - 1, 2, "both branches pass the three package lists to the generator")
const gen = readFileSync(join(root, "install/archinstall/gen-standard-config.py"), "utf8")
assert(gen.includes("def merge_packages"), "the generator merges the official package lists into the config")
assert(/^UMMITOS_REF=latest$/m.test(script), "the first boot clones the newest release")
assert(![gen, installSh, cmds].some((text) => text.includes("/etc/ummitos-first-boot.conf")), "nothing a person installs with overrides that release")
assert(gen.includes("mirror_config") && gen.includes("optional_repositories") && !gen.includes("additional-repositories"), "the generator configures mirror_config.optional_repositories for multilib instead of top-level additional-repositories")
const mergedJson = execFileSync("python3", ["-c", `
import ast, copy, json, pathlib, sys
src = pathlib.Path(sys.argv[1]).read_text()
tree = ast.parse(src)
mod = ast.Module(body=[n for n in tree.body if isinstance(n, (ast.Import, ast.ImportFrom, ast.FunctionDef))], type_ignores=[])
ns = {}
exec(compile(mod, sys.argv[1], "exec"), ns)
merge_packages = ns["merge_packages"]
base = json.loads(pathlib.Path(sys.argv[2]).read_text())

c1 = copy.deepcopy(base)
merge_packages(c1, [(sys.argv[3], True), (sys.argv[4], True)])

c2 = {"mirror_config": {"mirror_regions": {"World": ["https://example.com"]}, "optional_repositories": ["testing"]}}
merge_packages(c2, [(sys.argv[4], True)])
merge_packages(c2, [(sys.argv[4], True)])

c3 = copy.deepcopy(base)
merge_packages(c3, [(sys.argv[3], True), (sys.argv[4], False)])

print(json.dumps({"gpu": c1, "preserved": c2, "no_gpu": c3}))
`, join(root, "install/archinstall/gen-standard-config.py"), path, join(root, "install/packages_main"), join(root, "install/packages_gpu")], { encoding: "utf8" })
const merged = JSON.parse(mergedJson)
assert(Object.keys(merged.gpu).every((k) => read.has(k)), "every key produced by merge_packages is read by archinstall 4.5")
assert.deepEqual(merged.gpu.mirror_config, { optional_repositories: ["multilib"] }, "merging packages_gpu sets mirror_config.optional_repositories to include multilib")
assert(merged.gpu.packages.includes("lib32-mesa"), "merging packages_gpu includes multilib packages")
assert.deepEqual(merged.preserved.mirror_config, { mirror_regions: { World: ["https://example.com"] }, optional_repositories: ["testing", "multilib"] }, "merge_packages preserves existing mirror_config keys and avoids duplicate multilib")
assert.equal(merged.no_gpu.mirror_config, undefined, "mirror_config is not added when packages_gpu is disabled")
assert(installSh.includes('python3 "$gen" --copy-wifi'), "install.sh copies live ISO Wi-Fi profiles into NetworkManager after archinstall succeeds")
const wifiCheck = execFileSync("python3", ["-c", `
import os, pathlib, stat, subprocess, sys, tempfile
gen = sys.argv[1]
with tempfile.TemporaryDirectory() as d:
    src = pathlib.Path(d, "iwd")
    nm = pathlib.Path(d, "NetworkManager", "system-connections")
    src.mkdir()
    nm.parent.mkdir()
    (src / "HomeNet.psk").write_text("[Security]\\nPreSharedKey=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\\n")
    hex_ssid = "My WiFi\\\\".encode().hex()
    (src / f"={hex_ssid}.psk").write_text("[Security]\\nPassphrase=pa\\\\ss\\n[Settings]\\nAutoConnect=false\\n")
    (src / "Cafe.open").write_text("[Settings]\\n")
    subprocess.check_call(["python3", gen, "--copy-wifi", str(src), str(nm)])
    files = sorted(p.name for p in nm.iterdir())
    assert files == ["Cafe.nmconnection", "HomeNet.nmconnection", "My_WiFi.nmconnection"], files
    for p in nm.iterdir():
        assert stat.S_IMODE(p.stat().st_mode) == 0o600, p
    home = (nm / "HomeNet.nmconnection").read_text()
    assert "ssid=HomeNet\\n" in home and "psk=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\\n" in home and "autoconnect=true\\n" in home
    wifi = (nm / "My_WiFi.nmconnection").read_text()
    assert "ssid=My WiFi\\\\\\\\\\n" in wifi and "psk=pa\\\\\\\\ss\\n" in wifi and "autoconnect=false\\n" in wifi
    cafe = (nm / "Cafe.nmconnection").read_text()
    assert "[wifi-security]" not in cafe and "ssid=Cafe\\n" in cafe
    assert subprocess.run(["python3", gen, "--copy-wifi", str(src), str(pathlib.Path(d, "missing", "system-connections"))]).returncode == 0
print("ok")
`, join(root, "install/archinstall/gen-standard-config.py")], { encoding: "utf8" })
assert(wifiCheck.includes("Copied 3 Wi-Fi network(s)") && wifiCheck.trim().endsWith("ok"), "copy_wifi converts iwd .psk/.open profiles to 0600 NetworkManager connections")
console.log("archinstall config: ok")
