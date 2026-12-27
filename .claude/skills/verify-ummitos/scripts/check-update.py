#!/usr/bin/env python3
"""Drives script/misc/update.sh in a pseudo-terminal and checks which paru commands it runs.

paru and everything else that could change the system, use the network or make a sound is a stub, and HOME is a
scratch folder. Usage: check-update.py   (exit 0 = all hold)
"""
import fcntl, os, pty, re, select, shutil, signal, struct, subprocess, sys, tempfile, termios, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parents[4]
PARU = r"""#!/bin/bash
if [[ $1 == -Qua ]]; then
    case $(cat "$T/mode") in
        offline) echo 'error: error sending request' >&2; exit 1 ;;
        none) exit 1 ;;
    esac
    cat "$T/pending"
    exit 0
fi
if [[ $1 == -G ]]; then
    [[ $(cat "$T/mode") == nodownload ]] && exit 1
    pwd > "$T/review-dir"
    cp -r "$T/aur/${!#}"/* .
    exit 0
fi
echo "$*" >> "$T/calls"
[[ $(cat "$T/mode") != refuse || $* == *--noconfirm* ]]
"""
# installs 20 packages in 2 s, and like the real one stops at the next package on Ctrl+C or a closed window
PACMAN = r"""#!/bin/bash
[[ $2 == -- ]] && echo "$3 1-1"
[[ $1 == -S* ]] || exit 0
echo "pacman $*" >> "$T/calls"
trap 'exit 1' INT HUP
if [[ $1 == -Syuw ]]; then
    [[ $(cat "$T/mode") == slow ]] && for i in {1..10}; do sleep 0.1; done
    exit 0
fi
[[ -L $UMMITOS_KERNEL_HOOK ]] && echo "kernel kept" >> "$T/calls"
[[ $* == *--noconfirm* ]] || { read -rp 'Proceed? ' reply; [[ $reply == y ]] || exit 1; }
trap 'echo "transaction interrupted" >> "$UMMITOS_PACMAN_LOG"; exit 1' INT HUP
echo "transaction started" >> "$UMMITOS_PACMAN_LOG"
for i in {1..20}; do sleep 0.1; echo "installed $i" >> "$UMMITOS_PACMAN_LOG"; done
[[ $(cat "$T/mode") == broken ]] && exit 1
echo "transaction completed" >> "$UMMITOS_PACMAN_LOG"
"""
# starts the command outside this terminal's session, as a unit is
SYSTEMD_RUN = r"""#!/bin/bash
echo "systemd-run $*" >> "$T/unit"
while [[ $1 == -* ]]; do shift; done
setsid bash -c 'echo $$ > "$T/unit-pid"; exec "$@"' unit "$@" & wait $!
"""
SYSTEMCTL = r"""#!/bin/bash
[[ $1 == is-active ]] || { [[ $1 == show ]] && cat "$T/unit-pid"; exit 0; }
[[ -s $T/unit-pid ]] && kill -0 "$(cat "$T/unit-pid")" 2> /dev/null
"""
INHIBIT = r"""#!/bin/bash
echo "$1" >> "$T/unit"
while [[ $1 == -* ]]; do shift; done
exec "$@"
"""
NOTIFY = r"""#!/bin/bash
echo "$(grep -c installed "$UMMITOS_PACMAN_LOG") $*" >> "$T/notes"
exit 0
"""
LESS = """#!/bin/bash
cat > "$T/pager"
echo "secure=$LESSSECURE LESS=[$LESS] $*" > "$T/pager-args"
"""
RELEASE = r"""#!/bin/bash
[[ $1 == status ]] && { cat "$T/status" 2> /dev/null; exit 0; }
echo "release.sh $*" >> "$T/calls"
[[ $(cat "$T/mode") != broken ]]
"""
FOUR = "aaa 1-1 -> 2-1\nbbb 1-1 -> 2-1\nccc-git r1-1 -> latest-commit\nddd 1-1 -> 2-1\nheld 1-1 -> 2-1 [ignored]\n"


class Tui:
    def __init__(self, rows=40, pending=FOUR, mode="ok", clone=False):
        self.dir = Path(tempfile.mkdtemp())
        (self.dir / "bin").mkdir()
        (self.dir / "user/script/misc").mkdir(parents=True)
        self.put("pending", pending)
        self.put("mode", mode)
        self.put("calls", "")
        self.stub("paru", PARU)
        self.stub("less", LESS)
        self.put("notes", "")
        self.put("pacman.log", "")
        self.stub("pacman", PACMAN)
        self.stub("sudo", '#!/bin/bash\nexec "$@"\n')
        self.stub("systemd-run", SYSTEMD_RUN)
        self.stub("systemd-inhibit", INHIBIT)
        self.stub("systemctl", SYSTEMCTL)
        self.stub("notify-send", NOTIFY)
        for name in ("cp", "mount", "umount"):
            self.stub(name, f'#!/bin/bash\n[[ $1 == -r ]] && exec /usr/bin/cp "$@"\necho "{name} $*" >> "$T/mounts"\n[[ {name} != umount ]]\n')
        self.stub("mkdir", '#!/bin/bash\n[[ $1 == /usr/lib/modules/* ]] || exec /usr/bin/mkdir "$@"\n')
        for name in ("checkupdates", "flatpak", "qs", "curl", "pw-play"):
            self.stub(name, "#!/bin/bash\nexit 0\n")
        script = REPO / "script/misc"
        if clone:
            # a copy of script/misc, so the real update.sh finds a stub release.sh beside it
            script = Path(shutil.copytree(script, self.dir / "misc"))
            self.stub("../misc/release.sh", RELEASE)
            (self.dir / "user/UmmItOS/.git").mkdir(parents=True)
            self.stub("checkupdates", "#!/bin/bash\nexit 2\n")
        env = dict(os.environ, T=str(self.dir), HOME=str(self.dir / "user"), PATH=f"{self.dir}/bin:{os.environ['PATH']}",
                   XDG_STATE_HOME=str(self.dir / "user/.local/state"), XDG_CACHE_HOME=str(self.dir / "user"),
                   UMMITOS_PACMAN_LOG=str(self.dir / "pacman.log"), UMMITOS_KERNEL_HOOK=str(self.dir / "hooks/remove.hook"), TERM="xterm-256color", LANG="C.UTF-8")
        env.pop("LC_ALL", None)
        # doctor.sh would find the real desktop's clone through it
        env.pop("XDG_CONFIG_HOME", None)
        master, slave = pty.openpty()
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", rows, 80, 0, 0))
        self.proc = subprocess.Popen(["bash", str(script / "update.sh")], stdin=slave, stdout=slave, stderr=slave, env=env,
                                     preexec_fn=lambda: (os.setsid(), fcntl.ioctl(0, termios.TIOCSCTTY, 0), signal.signal(signal.SIGINT, signal.SIG_DFL)))
        os.close(slave)
        self.fd = master
        self.frame = ""
        self.settle()
        self.press("j")

    def put(self, name, text):
        (self.dir / name).write_text(text)

    def stub(self, name, text):
        self.put(f"bin/{name}", text)
        (self.dir / "bin" / name).chmod(0o755)

    def repo(self, name, base, commits):
        """What `paru -G name` downloads: a folder called base, with one commit for each {file: text}."""
        path = self.dir / "aur" / name / base
        path.mkdir(parents=True)
        git = ["git", "-C", str(path), "-c", "user.name=t", "-c", "user.email=t", "-c", "commit.gpgsign=false"]
        subprocess.run(git + ["init", "-q"], check=True)
        for files in commits:
            for file, text in files.items():
                (path / file).write_text(text)
            subprocess.run(git + ["add", "-A", "-f"], check=True)
            subprocess.run(git + ["commit", "-q", "-m", "x"], check=True)

    def settle(self, quiet=0.5):
        """Reads until the screen is still, and keeps the last whole frame."""
        data = b""
        while select.select([self.fd], [], [], quiet)[0]:
            try:
                data += os.read(self.fd, 65536)
            except OSError:
                break
        if data:
            text = data.decode(errors="replace").split("\x1b[H\x1b[2J")[-1]
            self.frame = re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", text).replace("\r", "")

    def press(self, keys):
        for key in keys:
            os.write(self.fd, b"\r" if key == "\n" else key.encode())
            self.settle()
        return self.frame

    def run(self):
        """Unticks pacman, runs the rest, and returns the paru upgrade commands."""
        self.press("k j\n")
        return self.calls()

    def calls(self):
        return (self.dir / "calls").read_text().splitlines()

    def installed(self):
        return (self.dir / "pacman.log").read_text().count("installed ")

    def over(self):
        return self.proc.poll() is not None or (self.dir / "user/script/misc/update.log").exists()

    def until(self, done, limit=8):
        """Reads the terminal until done() holds."""
        end = time.time() + limit
        while not done() and time.time() < end:
            if self.fd is None:
                time.sleep(0.05)
            else:
                self.settle(0.05)

    def close(self):
        self.count = self.installed()
        self.rc = self.proc.poll()
        self.seen = {n: (self.dir / n).read_text().splitlines() if (self.dir / n).exists() else [] for n in ("calls", "unit", "notes", "mounts")}
        try:
            os.killpg(self.proc.pid, 9)
        except ProcessLookupError:
            pass
        self.proc.wait()
        if self.fd is not None:
            os.close(self.fd)
        shutil.rmtree(self.dir)


def scenario(keys, before_run=lambda t: None, **options):
    t = Tui(**options)
    try:
        t.press(keys)
        before_run(t)
        return t.run(), t.frame
    finally:
        t.close()


failed = 0


def check(name, want, got):
    global failed
    ok = want == got
    failed += not ok
    print(f"{'ok  ' if ok else 'FAIL'} {name}" + ("" if ok else f"\n     expected {want}\n     got      {got}"))


calls, frame = scenario("")
check("without p, Enter does not run the AUR step and says why", ([], True), (calls, "press p, choose and review first" in frame))
check("auto-yes without p does not get round it", [], scenario("y")[0])


def upgrade(act=lambda t: None, keys=" y\n", mode="ok"):
    """Runs only the pacman step (auto-yes unless keys say otherwise), acts while it runs, and waits for the end."""
    t = Tui(mode=mode)
    try:
        os.write(t.fd, b" ")
        t.settle(0.2)
        os.write(t.fd, b"k")
        t.settle(0.2)
        os.write(t.fd, keys.strip(" ").replace("\n", "\r").encode())
        act(t)
        t.until(lambda: t.installed() == 20 or t.over(), 6)
        if t.fd is not None:
            t.settle(1.5)
        return t
    finally:
        t.close()


def press_twice(t):
    for n in (3, 10):
        t.until(lambda: t.installed() >= n)
        os.write(t.fd, b"\x03")


def close_window(t):
    t.until(lambda: t.installed() >= 3)
    os.close(t.fd)
    t.fd = None
    t.until(lambda: t.installed() == 20, 6)
    time.sleep(2.5)


def cancel_download(t):
    t.until(lambda: "pacman -Syuw --noconfirm" in t.calls())
    time.sleep(0.3)
    os.write(t.fd, b"\x03")


def answer_no(t):
    t.until(lambda: "pacman -Su" in t.calls())
    time.sleep(0.3)
    os.write(t.fd, b"n\n")


def ummitos(mode="ok", status="", kept=0):
    """Ticks only the UmmItOS row of an install with a clone, runs it and goes on to the results."""
    t = Tui(clone=True, pending="", mode=mode)
    try:
        t.put("status", status)
        if kept:
            (t.dir / "user/.local/state/ummitos").mkdir(parents=True, exist_ok=True)
            t.put("user/.local/state/ummitos/kept", "diff -r a b\n" * kept)
        rows = re.findall(r"\[(.)\] (\S+)", t.frame)
        noted = t.press("kky")
        t.press("a \n")
        results = t.press("x")
        return rows, noted, t.calls(), [f"release.sh update {t.dir}/user/UmmItOS"], results
    finally:
        t.close()


with ThreadPoolExecutor() as pool:
    runs = [pool.submit(upgrade, *a, **k) for a, k in (
        ((), {}), ((press_twice,), {}), ((close_window,), {}), ((cancel_download,), {"mode": "slow"}),
        ((answer_no,), {"keys": "\n"}), ((), {"mode": "broken"}))]
    current = pool.submit(ummitos, status="behind v9.9.9\n", kept=3)
    failing = pool.submit(ummitos, mode="broken")
    plain, held, closed, cancelled, refused, broken = [r.result() for r in runs]
check("the repo step downloads first, then installs with the old kernel kept",
      ["pacman -Syuw --noconfirm", "pacman -Su --noconfirm", "kernel kept"], plain.seen["calls"])
check("it installs in its own unit, under a lock on power-off, sleep, the power key and the lid", (True, True),
      ("--unit=ummitos-upgrade" in plain.seen["unit"][0], plain.seen["unit"][-1] == "--what=shutdown:sleep:handle-power-key:handle-lid-switch"))
check("the old kernel's modules are kept out of pacman's reach", ["cp -al", "mount --bind"], [" ".join(c.split()[:2]) for c in plain.seen["mounts"][:2]])
check("a finished upgrade says so", True, "System updated" in plain.seen["notes"][-1])
check("Ctrl+C does not stop an install, and the updater carries on after it", (20, True), (held.count, "Press any key" in held.frame))
notes = [n for n in held.seen["notes"] if "Still upgrading" in n]
check("Ctrl+C is answered at once, and a second press does not stack another notice", (1, True), (len(notes), int(notes[0].split()[0]) < 8))
check("closing the window does not stop an install", 20, closed.count)
check("closing it offers the way back, then says how it ended", (True, True),
      (any("open=Show progress" in n for n in closed.seen["notes"]), "System updated" in closed.seen["notes"][-1]))
check("Ctrl+C while downloading cancels before anything is installed, and leaves", (["pacman -Syuw --noconfirm"], 0, 130),
      (cancelled.seen["calls"], cancelled.count, cancelled.rc))
check("answering n installs nothing", 0, refused.count)
check("an install that stops part way is not called a success", True, "Update did not finish" in broken.seen["notes"][-1])

t = Tui()
try:
    t.press(" ")
    paru_calls = (t.press("ky\n"), t.calls())[1]
finally:
    t.close()
check("with the AUR row unticked, Enter runs no paru upgrade", [], [c for c in paru_calls if "paru" in c or c.startswith("-S")])
check("the AUR row says p comes first", True, all(w in frame for w in ("p first", "supply-chain")))
check("unticked packages are ignored", ["-Sua --batchinstall --ignore bbb,ddd"], scenario("pj jj \n")[0])
check("all ticked needs no ignore list", ["-Sua --batchinstall"], scenario("p\n")[0])
check("y in the list is for that package, after the ones that ask",
      ["-Sua --batchinstall --ignore aaa,ddd", "-Sua --batchinstall --noconfirm --ignore bbb,ccc-git,ddd"], scenario("pyjjj \n")[0])
check("auto-yes on the row fills the list, and y there makes one ask",
      ["-Sua --batchinstall --ignore bbb,ccc-git,ddd", "-Sua --batchinstall --noconfirm --ignore aaa"], scenario("ypy\n")[0])
check("y on the row after p sets only the picked ones", ["-Sua --batchinstall --noconfirm --ignore aaa"], scenario("p \ny")[0])
check("q in the list is not a review, so Enter is still refused", [], scenario("p q")[0])
check("n in the list does not leave the updater", ["-Sua --batchinstall --ignore aaa"], scenario("pn \n")[0])
check("a second p keeps the choices", ["-Sua --batchinstall --ignore aaa"], scenario("p \np\n")[0])
check("p ticks the AUR row again", ["-Sua --batchinstall --ignore aaa"], scenario(" p \n")[0])
check("an update that appears after p is ignored", ["-Sua --batchinstall --ignore aaa,new"],
      scenario("p \n", lambda t: t.put("pending", FOUR + "new 1-1 -> 2-1\n"))[0])
check("going offline after p upgrades nothing", [], scenario("p\n", lambda t: t.put("mode", "offline"))[0])
check("nothing left to upgrade after p runs nothing", [], scenario("p\n", lambda t: t.put("mode", "none"))[0])
check("nothing waiting at p lets Enter through to the step", True, "None of the AUR packages you picked" in scenario("p", mode="none")[1])
check("an update that appears after nothing was waiting is not upgraded", [],
      scenario("p", lambda t: t.put("mode", "ok"), mode="none")[0])
check("refusing the ones that ask stops the auto-yes ones", ["-Sua --batchinstall --ignore aaa"],
      scenario("py\n", lambda t: t.put("mode", "refuse"))[0])


def note(keys, **options):
    t = Tui(**options)
    try:
        return t.press(keys)
    finally:
        t.close()


frame = note("")
check("without a clone there is no UmmItOS row", False, "] UmmItOS" in frame)
rows, noted, calls, want, results = current.result()
check("with a clone the UmmItOS row is last and ticked", ("✔", "UmmItOS"), rows[-1])
check("y on the UmmItOS row says it has no auto-yes", True, "UmmItOS has no auto-yes." in noted)
check("only that row ticked runs one release update and no package upgrade", want, calls)
check("a release still behind is said to be waiting, with no word about packages", (True, False, False),
      ("UmmItOS v9.9.9 is still waiting" in results, "package update(s)" in results, "Nothing left to update" in results))
check("the results name the kept configs and their file, inside the box", (True, True),
      ("3 edited config(s) not updated: ~/.local/state/ummitos/kept" in results,
       max(len(l.rstrip()) for l in results.split("\n")) <= 78))
results = failing.result()[-1]
check("a failing UmmItOS update is a failed step, not a success", (True, True, False),
      ("Finished with 1 failed step(s)" in results, "✘ UmmItOS" in results, "Update complete" in results))

widths = {len(l.strip()) for l in frame.split("\n") if l.strip()[:1] == "│" and l.strip()[-1:] == "│"}
check("the main checklist's right border is straight", 1, len(widths))
check("offline says so", True, "Are you online?" in note("p", mode="offline"))
check("nothing waiting says so", True, "No AUR updates are waiting" in note("p", mode="none"))
check("p on another row says where it works", True, "AUR row only" in note("kp"))
frame = note("p")
check("the list shows versions and what is held back", (True, True, False),
      ("2-1, now 1-1" in frame, "1 held back" in frame, "│ held" in frame))
check("the row says what was picked", True, "3 of 4 picked, 1 auto-yes" in note("p jy\n"))


def release(version, pkgbuild, **more):
    return {".SRCINFO": f"pkgbase = x\n\tpkgver = {version}\n\tpkgrel = 1\n", "PKGBUILD": pkgbuild, **more}


def review(commits, mode="ok", keys="pjr"):
    t = Tui(mode=mode)
    try:
        if commits:
            t.repo("bbb", "bbb-base", commits)
        t.press("p")
        t.put("mode", mode)
        t.press(keys[1:])
        read = lambda name: (t.dir / name).read_text() if (t.dir / name).exists() else ""
        place = read("review-dir").strip()
        text = re.sub(r"\x1b\[[0-9;]*m", "", read("pager"))
        frame = t.frame
        t.press("\n")
        return text, read("pager-args"), frame, bool(place) and not Path(place).exists(), read("pager"), t.run()
    finally:
        t.close()


text, args, frame, gone, raw, calls = review([
    release("0", "first\n"), release("1", "installed\n"), release("1", "quiet edit\n"),
    release("2", "evil\x1b[8mhidden\rline\n" + "x" * 300 + "END\n", **{".gitattributes": "* binary -diff\n"}),
    release("3", "evil\x1b[8mhidden\rline\n" + "x" * 300 + "END\n")])
check("r compares the installed version with the newest", (True, True, False, False),
      ("1-1 installed, 3-1 is the newest" in text, "-installed" in text, "-first" in text, "pkgver" in text))
check("attributes cannot hide a file, nor control characters its text", (True, True, False, False),
      ("+evil?[8mhidden?line" in text, "xEND" in text, "Binary files" in text, "\x1b[8m" in raw or "\r" in raw))
check("less cannot run commands, cut lines or close by itself", ("secure=1 LESS=[] -R", False),
      (args[:19], any(flag in args.split() for flag in ("-S", "-F"))))
check("after r the list is back, the download is gone and nothing else changed", (True, True, ["-Sua --batchinstall"]),
      ("AUR packages" in frame and "❯ [✔] bbb" in frame, gone, calls))
text = review([release("7", "whole file\n"), release("8", "whole new file\n")])[0]
check("a version that is not in the history shows every file", (True, True), ("not in its history" in text, "+whole new file" in text))
text = review([release("1", "same\n"), release("2", "same\n")])[0]
check("no change in the build files says so", True, "No build file has changed" in text)
text, _, frame, *_ = review(None, mode="nodownload")
check("a failed download says so and opens nothing", ("", True), (text, "Could not download bbb" in frame))
check("r on the main screen says what to do", True, "Press p on the AUR row first" in note("r"))
frame = note("p")
check("the list warns about the AUR", True, "malware has been found there" in note("p"))
check("the list explains its keys", True, all(w in frame for w in ("How to use", "review what changed", "skips its own review", "enter again starts")))
check("every line of the list fits", True, max(len(l.rstrip()) for l in frame.split("\n")) <= 78)

many = "".join(f"package-with-quite-a-long-name-number-{i:02} 1-1 -> 2-1\n" for i in range(30))
for keys in ("p", "p" + "j" * 15, "pk"):
    frame = note(keys, rows=24, pending=many)
    lines = frame.split("\n")
    boxed = [len(l.strip()) for l in lines if l.strip()[:1] in tuple("│┌└") and l.strip()[-1:] in tuple("│┐┘")]
    check(f"30 packages fit in 24 lines, with the cursor in view ({len(keys) - 1} moves)", (True, True, 1),
          (len(lines) <= 24, "❯" in frame and "more" in frame, len(set(boxed))))

sys.exit(1 if failed else 0)
