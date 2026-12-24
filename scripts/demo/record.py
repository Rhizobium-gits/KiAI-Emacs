"""Record a terminal session to an asciicast (v2) file.

    record.py OUT.cast SCRIPT.txt

A shell runs in a pseudo-terminal; the lines of SCRIPT are typed into
it, a key at a time, and everything the terminal shows is written down
with its time.  Nothing is added to the output and nothing is taken
from it.  In SCRIPT:

    $ COMMAND        type COMMAND at the shell prompt and wait for the next prompt
    > LINE           type LINE at the prompt of the agent shell and wait for its prompt
    >! LINE          the same, and wait for the shell prompt (the line leaves the agent shell)
    sleep SECONDS    wait, and mark the wait as one to keep whole in the video

The project is the one that setup.sh makes.
"""
import json, os, pty, re, select, sys, time

COLS, ROWS = 108, 30
PROMPT = "tally $ "
out_path, script_path = sys.argv[1], sys.argv[2]

env = dict(os.environ, PS1=PROMPT, TERM="xterm-256color", LANG="en_US.UTF-8",
           KIAI_HOME="/tmp/kiai-demo/home", PATH="/tmp/kiai-demo/bin:" + os.environ["PATH"],
           BASH_SILENCE_DEPRECATION_WARNING="1", KIAI_LANG="en")
pid, fd = pty.fork()
if pid == 0:
    os.chdir("/tmp/kiai-demo/tally")
    os.execvpe("/bin/bash", ["bash", "--norc", "--noprofile"], env)

import fcntl, struct, termios
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", ROWS, COLS, 0, 0))

cast = open(out_path, "w", encoding="utf-8")
cast.write(json.dumps({"version": 2, "width": COLS, "height": ROWS, "timestamp": int(time.time())}) + "\n")
t0 = time.time()
seen = ""


def pump(timeout):
    """Read what the terminal shows for up to TIMEOUT seconds; return whether anything came."""
    global seen
    r, _, _ = select.select([fd], [], [], timeout)
    if not r:
        return False
    try:
        data = os.read(fd, 65536)
    except OSError:
        return False
    text = data.decode("utf-8", "replace")
    cast.write(json.dumps([round(time.time() - t0, 3), "o", text]) + "\n")
    cast.flush()
    seen += text
    return True


def wait_for(pattern, limit=3600):
    global seen
    end = time.time() + limit
    while time.time() < end:
        if re.search(pattern, re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", seen)[-4000:]):
            # let the rest of the screen arrive
            while pump(0.3):
                pass
            return
        pump(0.2)
    raise SystemExit(f"no {pattern!r} after {limit} s")


def type_line(line):
    global seen
    for ch in line:
        os.write(fd, ch.encode())
        pump(0.045 if ch != " " else 0.09)
    t = time.time() + 0.5
    while time.time() < t:
        pump(0.1)
    seen = ""
    os.write(fd, b"\r")


def quiet(seconds=2.5):
    """Wait until the terminal has shown nothing new for SECONDS."""
    last = time.time()
    while time.time() - last < seconds:
        if pump(0.2):
            last = time.time()


SHELL = re.escape(PROMPT) + r"$"
AGENT = r"kiai> $"
wait_for(SHELL, 20)
for raw in open(script_path, encoding="utf-8"):
    raw = raw.rstrip("\n")
    if not raw or raw.startswith("#!"):
        continue
    if raw.startswith("sleep "):
        t = time.time() + float(raw.split()[1])
        while time.time() < t:
            pump(0.1)
        cast.write(json.dumps([round(time.time() - t0, 3), "m", raw.split()[1]]) + "\n")
    elif raw.startswith("$~ "):
        type_line(raw[3:])
        wait_for(r"kiai> ", 120)
        quiet(1.5)
    elif raw.startswith("$ "):
        type_line(raw[2:])
        wait_for(SHELL + "|" + AGENT)
    elif raw.startswith(">! "):
        type_line(raw[3:])
        wait_for(SHELL)
    elif raw.startswith("> "):
        type_line(raw[2:])
        wait_for(r"kiai> ", 600)
        quiet(1.5)
    else:
        raise SystemExit(f"bad line: {raw}")
t = time.time() + 2
while time.time() < t:
    pump(0.1)
os.write(fd, b"exit\r")
cast.close()
