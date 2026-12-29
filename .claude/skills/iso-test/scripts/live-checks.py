#!/usr/bin/env python3
# Runs the live session's checks over the serial console: logs in as ummitos, then runs each check.
# Usage: live-checks.py <serial socket> <packages file> [transcript file]
# Prints one PASS or FAIL line per check and exits 1 on any FAIL. A timed-out command is always a FAIL.
import re
import socket
import sys
import time
import uuid

ANSI = re.compile(r"\x1b(\[[0-9;?]*[A-Za-z]|\][^\x07\x1b]*(\x07|\x1b\\)|[()][A-Z0-9])")
LOGIN_PROMPT = r"(?m)^\S+ login: *$"
TIMED_OUT = 124
SERIAL = None


def clean(data):
    return ANSI.sub("", data.decode(errors="replace")).replace("\r", "")


class Serial:
    def __init__(self, path):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(1)
        self.sock.connect(path)
        self.buf = b""  # what the current step is looking at; cleared between steps
        self.log = b""  # everything the console printed, for the transcript

    def receive(self):
        try:
            data = self.sock.recv(65536)
        except socket.timeout:
            return
        if not data:
            raise ConnectionError("the serial socket closed: the VM has stopped")
        self.buf += data
        self.log += data

    def send(self, text):
        self.sock.sendall(text.encode())

    def read_for(self, seconds):
        end = time.time() + seconds
        while time.time() < end:
            self.receive()

    def wait_for(self, pattern, seconds):
        end = time.time() + seconds
        while time.time() < end:
            if re.search(pattern, clean(self.buf)):
                return True
            self.receive()
        return bool(re.search(pattern, clean(self.buf)))

    def run(self, command, seconds=60):
        """Runs a command in the shell. Returns (exit status, output); the status is TIMED_OUT when it did not finish."""
        # The markers are split with "" in the typed text, so the echo of the typed line never matches them.
        # zsh adds a "%" and spaces after a line, so the begin marker is matched up to the end of its line.
        tag = uuid.uuid4().hex[:10]
        start = len(self.buf)
        self.send(f'echo __BE""G_{tag}\n{command}\necho __EN""D_{tag}:$?__\n')
        begin = re.compile(rf"__BEG_{tag}[^\n]*\n")
        pattern = re.compile(rf"__END_{tag}:(\d+)__")
        end = time.time() + seconds
        while time.time() < end:
            if pattern.search(clean(self.buf[start:])):
                break
            self.receive()
        text = clean(self.buf[start:])
        m = pattern.search(text)
        if not m:
            self.send("\x03")  # stop the command, so its output does not land in the next check
            self.read_for(2)
            return TIMED_OUT, text
        b = begin.search(text)
        body = text[b.end(): m.start()] if b else text[: m.start()]
        # lines that are only the echo of a typed marker are not output
        kept = [ln for ln in body.split("\n") if '""' not in ln]
        return int(m.group(1)), "\n".join(kept).strip()


def login(serial, user, password):
    """Returns None when a shell is running as the user, otherwise the reason it is not."""
    # Wait for a login prompt printed after this point. An extra newline sent at the prompt makes the getty print
    # a second prompt, so a newline is sent only when no prompt has come for a while.
    serial.buf = b""
    for _ in range(10):
        if serial.wait_for(LOGIN_PROMPT, 12):
            break
        serial.send("\n")
    else:
        return "no login prompt appeared on the serial console"
    serial.buf = b""
    serial.send(f"{user}\n")
    if not serial.wait_for(r"Password:", 20):
        return f"no Password prompt after '{user}'"
    serial.send(f"{password}\n")
    if serial.wait_for(r"Login incorrect", 15):
        return "the password was refused (Login incorrect)"
    # A shell is proven by a command that runs in it, not by the absence of an error message.
    rc, _out = serial.run("true", 40)
    if rc != 0:
        return f"no shell after the password (exit {rc})"
    return None


def main():
    global SERIAL
    serial_path, packages_path = sys.argv[1], sys.argv[2]
    packages = [ln.strip() for ln in open(packages_path) if ln.strip()]
    serial = Serial(serial_path)
    SERIAL = serial
    results = []

    def record(ok, line):
        results.append(("PASS" if ok else "FAIL", line))

    def check(name, command, want=lambda rc, out: rc == 0, seconds=60, poll=0):
        """Runs command until want() holds or the poll window ends. A timed-out command is a FAIL."""
        deadline = time.time() + poll
        while True:
            rc, out = serial.run(command, seconds)
            if rc == TIMED_OUT:
                record(False, f"{name}: timed out after {seconds} s")
                return
            if want(rc, out) or time.time() >= deadline:
                record(want(rc, out), name if want(rc, out) else f"{name}: exit {rc} {out[:200]}")
                return
            time.sleep(5)

    # root cannot log in: a password for the locked root account is refused
    if not serial.wait_for(LOGIN_PROMPT, 240):
        record(False, "a login prompt appears on the serial console within 240 s")
        return finish(results)
    serial.buf = b""
    serial.send("root\n")
    if not serial.wait_for(r"Password:", 30):
        record(False, "root login: no Password prompt")
    else:
        serial.send("ummitos\n")
        record(serial.wait_for(r"Login incorrect", 30), "root cannot log in on the serial console")

    why = login(serial, "ummitos", "ummitos")
    if why:
        record(False, f"ummitos logs in on the serial console with password ummitos: {why}")
        return finish(results)
    record(True, "ummitos logs in with password ummitos")
    # zsh's line editor echoes typed input into the output, so the checks run in bash (as install-vm-serial.py does)
    serial.send("exec bash --norc --noprofile\n")
    serial.read_for(2)
    serial.send("export PS1= PS2=; stty -echo 2>/dev/null\n")
    serial.read_for(2)
    rc, _out = serial.run("true", 20)
    if rc != 0:
        record(False, f"the bash shell did not start (exit {rc})")
        return finish(results)

    check("the user is ummitos, uid 1000", "echo \"$(id -un) $(id -u)\"",
          want=lambda rc, out: out.split() == ["ummitos", "1000"])
    check("sudo is not in the live system", "command -v sudo", want=lambda rc, out: rc != 0)
    check("archinstall is not in the live system", "command -v archinstall", want=lambda rc, out: rc != 0)
    check("no install scripts in the live home",
          "test ! -e ~/install-menu.sh && test ! -e ~/setup.sh && test ! -d ~/install")
    check("greetd is not in the live system", "command -v greetd", want=lambda rc, out: rc != 0)

    check("every package in the list is installed",
          f"for p in {' '.join(packages)}; do pacman -Q \"$p\" >/dev/null 2>&1 || echo \"$p\"; done; true",
          want=lambda rc, out: out.strip() == "", seconds=180)
    # the programs the desktop and CLAUDE.md name, with the package that provides each one in packages_main
    tools = ("Hyprland hyprctl qs kitty zsh starship fastfetch mpv yazi grim zbarimg nmcli bluetoothctl wpctl fcitx5 "
             "wl-copy cliphist hypridle hyprpicker playerctl gpu-screen-recorder tesseract upower notify-send magick wlrctl")
    check("the desktop programs are on the PATH",
          f"for c in {tools}; do command -v \"$c\" >/dev/null 2>&1 || echo \"$c\"; done; true",
          want=lambda rc, out: out.strip() == "")
    check("the live user is in audio, video, input and render",
          "id -nG", want=lambda rc, out: {"audio", "video", "input", "render"} <= set(out.split()))
    check("oh-my-zsh is not in the image", "test ! -e ~/.oh-my-zsh")
    check("bluetooth.service is enabled", "systemctl is-enabled bluetooth.service",
          want=lambda rc, out: out.strip() == "enabled")
    check("the shell's entry file is in place", "test -f ~/.config/quickshell/ummitos/shell.qml")
    check("the shell's icon font is found", "fc-match -f '%{family}' 'Material Symbols Rounded'",
          want=lambda rc, out: "Material Symbols Rounded" in out)
    check("the wallpaper folder holds only the shipped pictures",
          "test -n \"$(ls -A ~/.wallpaper)\" && ! ls -A ~/.wallpaper | grep -qvE '\\.(png|jpe?g)$'")
    check("zsh config parses", "zsh -n ~/.zshrc")
    check("every shipped shell script parses", "find ~/script -name '*.sh' -print0 | xargs -0 -n1 bash -n", seconds=120)
    check("the network has a default route", "ip -4 route show default | grep -q default", poll=90)
    check("no NVIDIA packages are installed", "pacman -Qq | grep -q '^nvidia'", want=lambda rc, out: rc != 0)

    # The desktop starts on tty1 by itself after the autologin; poll, since it can start after the checks above.
    check("Hyprland is running on tty1", "pgrep -x Hyprland", poll=90)
    check("exactly one Hyprland runs", "pgrep -x Hyprland | wc -l", want=lambda rc, out: out.strip() == "1")
    check("the shell (qs) is running", "pgrep -x qs", poll=90)
    return finish(results)


def finish(results):
    for kind, text in results:
        print(kind, text)
    return 0 if results and all(kind == "PASS" for kind, _ in results) else 1


if __name__ == "__main__":
    status = 1
    try:
        status = main()
    except (ConnectionError, OSError) as err:
        print("FAIL the live session stopped: " + str(err))
    finally:
        # the whole serial session, so a failure can be read afterwards
        if SERIAL is not None and len(sys.argv) > 3:
            with open(sys.argv[3], "w") as transcript:
                transcript.write(clean(SERIAL.log))
    sys.exit(status)
