#!/usr/bin/env python3
"""Drives script/misc/update.sh in a pseudo-terminal and checks which paru commands it runs.

paru and everything else that could change the system, use the network or make a sound is a stub, and HOME is a
scratch folder. Usage: check-update.py   (exit 0 = all hold)
"""
import fcntl, os, pty, re, select, shutil, struct, subprocess, sys, tempfile, termios, time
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
LESS = """#!/bin/bash
cat > "$T/pager"
echo "secure=$LESSSECURE LESS=[$LESS] $*" > "$T/pager-args"
"""
FOUR = "aaa 1-1 -> 2-1\nbbb 1-1 -> 2-1\nccc-git r1-1 -> latest-commit\nddd 1-1 -> 2-1\nheld 1-1 -> 2-1 [ignored]\n"


class Tui:
    def __init__(self, rows=40, pending=FOUR, mode="ok"):
        self.dir = Path(tempfile.mkdtemp())
        (self.dir / "bin").mkdir()
        (self.dir / "user/script/misc").mkdir(parents=True)
        self.put("pending", pending)
        self.put("mode", mode)
        self.put("calls", "")
        self.stub("paru", PARU)
        self.stub("less", LESS)
        self.stub("pacman", '#!/bin/bash\n[[ $2 == -- ]] && echo "$3 1-1"\nexit 0\n')
        self.stub("sudo", '#!/bin/bash\necho "$*" >> "$T/sudo"\nexit 0\n')
        for name in ("checkupdates", "flatpak", "notify-send", "qs", "curl", "systemctl", "pw-play"):
            self.stub(name, "#!/bin/bash\nexit 0\n")
        env = dict(os.environ, T=str(self.dir), HOME=str(self.dir / "user"), PATH=f"{self.dir}/bin:{os.environ['PATH']}",
                   XDG_STATE_HOME=str(self.dir / "user"), XDG_CACHE_HOME=str(self.dir / "user"), TERM="xterm-256color", LANG="C.UTF-8")
        env.pop("LC_ALL", None)
        master, slave = pty.openpty()
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", rows, 80, 0, 0))
        self.proc = subprocess.Popen(["bash", str(REPO / "script/misc/update.sh")], stdin=slave, stdout=slave, stderr=slave, env=env, start_new_session=True)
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

    def close(self):
        try:
            os.killpg(self.proc.pid, 9)
        except ProcessLookupError:
            pass
        self.proc.wait()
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


def only_pacman():
    t = Tui()
    try:
        t.press(" \n")
        sudo = (t.dir / "sudo").read_text().splitlines() if (t.dir / "sudo").exists() else []
        return t.calls(), sudo
    finally:
        t.close()


paru_calls, sudo_calls = only_pacman()
check("with the AUR row unticked, Enter runs no paru upgrade", [], paru_calls)
check("with the AUR row unticked, the repo step is sudo pacman -Syu", ["pacman -Syu"], sudo_calls)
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


widths = {len(l.strip()) for l in note("").split("\n") if l.strip()[:1] == "│" and l.strip()[-1:] == "│"}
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
