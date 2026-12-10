#!/usr/bin/env python3
# Serial side of install-vm.sh: `login` waits for the ISO's prompt and signs in as root, `exec` runs one command and returns its exit code.
import re, socket, sys, time, uuid

ANSI = re.compile(r"\x1b(\[[0-9;?]*[A-Za-z]|\][^\x07\x1b]*(\x07|\x1b\\)|[()][A-Z0-9])")


def clean(b):
    return ANSI.sub("", b.decode(errors="replace")).replace("\r", "")


def connect(path):
    s = socket.socket(socket.AF_UNIX)
    s.connect(path)
    s.settimeout(1)
    return s


def drain(s, until, limit):
    buf = b""
    end = time.time() + limit
    while time.time() < end:
        try:
            buf += s.recv(65536)
        except socket.timeout:
            pass
        m = until(buf)
        if m:
            return buf, m
    return buf, None


def login(s):
    # A fresh boot shows "login:"; an open session answers a newline with a prompt that has no such word.
    for _ in range(40):
        s.sendall(b"\n")
        buf, _m = drain(s, lambda b: None, 2)
        text = clean(buf)
        if "login:" in text:
            s.sendall(b"root\n")
            drain(s, lambda b: None, 3)
        elif re.search(r"[#$] ?$", text.rstrip("\n")) or "@archiso" in text:
            break
    s.sendall(b"exec bash --norc --noprofile\n")
    drain(s, lambda b: None, 1)
    s.sendall(b"export PS1=; stty -echo 2>/dev/null; true\n")
    drain(s, lambda b: None, 1)
    return True


NOISE = re.compile(r"\d+(\.\d+)? [KMG]iB/s|\[#*-*\]|^\s*\(\s*\d+/\d+\)")


def run(s, cmd, limit):
    # Lines are printed as they arrive, so a long command (an install) shows where it is; progress bars are dropped.
    tag = uuid.uuid4().hex[:8]
    s.sendall(("%s\necho __EN\"\"D_%s:$?__\n" % (cmd, tag)).encode())
    rx = re.compile(rb"__END_%s:(\d+)__" % tag.encode())
    first = cmd.strip().splitlines()[0].strip()
    buf, shown, end = b"", 0, time.time() + limit
    while time.time() < end:
        try:
            buf += s.recv(65536)
        except socket.timeout:
            pass
        m = rx.search(buf)
        lines = clean(buf[: m.start()] if m else buf).split("\n")
        for ln in (lines if m else lines[:-1])[shown:]:
            if ln.strip() and ln.strip() != first and not NOISE.search(ln):
                print(ln, flush=True)
        shown = len(lines) if m else len(lines) - 1
        if m:
            return int(m.group(1))
    print("TIMEOUT")
    return 124


def main():
    sock, verb = sys.argv[1], sys.argv[2]
    s = connect(sock)
    if verb == "login":
        login(s)
        print("logged in")
        return 0
    return run(s, sys.argv[3], float(sys.argv[4]) if len(sys.argv) > 4 else 60)


sys.exit(main())
