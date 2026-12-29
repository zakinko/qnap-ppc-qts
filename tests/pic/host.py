"""host.py TSPIC SOCKET LOG: tspic against a PIC on a pty.  TSPIC is built with
that SOCKET, and with an EVENT_PROG that adds its argument to LOG.  Run as root."""
import os, pty, random, select, signal, socket, subprocess, sys, termios, time

prog, sock, log = sys.argv[1:]
bad = 0

def check(name, got, want):
    global bad
    ok = got == want
    bad += not ok
    print("ok" if ok else "NOT OK", name, "" if ok else f"{got!r}, not {want!r}", flush=True)

def ask(cmd):
    return subprocess.run([prog, cmd], stderr=subprocess.DEVNULL).returncode

def events():
    return open(log).read().split() if os.path.exists(log) else []

def got(fd, t=0.3):
    out = b""
    while select.select([fd], [], [], t)[0]:
        out += os.read(fd, 256)
    return list(out)

def start(tty):
    d = subprocess.Popen([prog, "-d", tty])
    for _ in range(50):
        if os.path.exists(sock): break
        time.sleep(0.1)
    return d

want = {"power-blink": 76, "power-on": 77, "beep": 80, "beep-long": 81, "status-red-blink": 84,
        "status-green-blink": 85, "status-green": 86, "status-red": 87, "status-both-blink": 88, "status-off": 89}
check("without the daemon a command fails", ask("beep"), 1)
master, slave = pty.openpty()
tty = os.ttyname(slave)
d = start(tty)
for name, byte in want.items():
    check(name, (ask(name), got(master)), (0, [byte]))
check("an unknown command", (ask("reset"), got(master)), (2, []))
check("a second daemon", subprocess.run([prog, "-d", tty], stderr=subprocess.DEVNULL).returncode, 1)
check("the first one is still there", ask("beep"), 0)
got(master)
check("mode of the socket", oct(os.stat(sock).st_mode & 0o777), "0o700")

for c in b"Af\x00\xff", b"", b"PP":
    s = socket.socket(socket.AF_UNIX, socket.SOCK_SEQPACKET)
    s.connect(sock)
    if c: s.send(c)
    else: s.close(); continue
    r = s.recv(1)
    s.close()
    check(f"request {c!r}", (r, got(master)), (b"\1", []) if c[:1] != b"P" else (b"\0", [80]))
s = socket.socket(socket.AF_UNIX, socket.SOCK_SEQPACKET)
s.connect(sock)
t = time.time()
check("behind a client that says nothing", (ask("beep"), time.time() - t < 2.5), (0, True))
s.close()
got(master)

for byte, name in (0x40, "power"), (0x68, "copy"), (0x6a, "reset"):
    os.write(master, bytes([byte]))
    time.sleep(0.5)
    check(name, events()[-1:], [name])
n = len(events())
os.write(master, bytes([0x40] * 100))
time.sleep(1)
check("the same again at once is nothing new", len(events()) - n <= 1, True)
time.sleep(3)
n = len(events())
noise = [b for b in range(256) if b not in b"@hj"]
os.write(master, bytes(noise))
random.seed(1)
for _ in range(200):
    os.write(master, bytes(random.choices(noise, k=200)))
    time.sleep(0.002)
time.sleep(1)
check("other bytes are nothing", len(events()) - n, 0)
os.write(master, b"\xff\xff@")
time.sleep(0.5)
check("a button after them", events()[n:], ["power"])

termios.tcflow(slave, termios.TCOOFF)
t = time.time()
check("a port that takes nothing", ask("beep"), 1)
check("and that is seen soon", time.time() - t < 3, True)
time.sleep(2)
os.write(master, b"h")
time.sleep(1.5)
check("the buttons go on", events()[-1:], ["copy"])
termios.tcflow(slave, termios.TCOON)
got(master)
check("and then it goes on", (ask("status-green"), got(master)), (0, [86]))

d.send_signal(signal.SIGTERM)
check("the end", (d.wait(5), os.path.exists(sock)), (0, False))
d = start(tty)
d.kill(); d.wait()
check("a socket left behind", os.path.exists(sock), True)
check("nobody behind it", ask("beep"), 1)
d = start(tty)
time.sleep(0.5)
check("a new start", (ask("beep"), got(master)), (0, [80]))
os.close(slave); os.close(master)
check("the port goes away", d.wait(5), 1)
check("no port", subprocess.run([prog, "-d", "/dev/null"], stderr=subprocess.DEVNULL).returncode, 1)
sys.exit(bad != 0)
