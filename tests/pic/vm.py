"""vm.py KERNEL IRD DISK: the drivers of the kernel, and tspic, against a PIC
played by this program on the second serial port of a guest"""
import os, random, select, socket, subprocess, sys, time

kernel, ird, disk = sys.argv[1:]
SOCK, LOG = "/w/pic.sock", "/w/pic.log"
for f in SOCK, LOG:
    if os.path.exists(f): os.unlink(f)
q = subprocess.Popen(["qemu-system-ppc", "-M", "pegasos2", "-cpu", "750cxe_v3.1b", "-m", "64",
    "-display", "none", "-serial", "file:" + LOG, "-monitor", "none", "-no-reboot",
    "-kernel", kernel, "-initrd", ird, "-append", "console=ttyS0 panic=1 loglevel=4",
    "-device", "sii3112,id=sata", "-drive", "if=none,id=d0,format=raw,file=" + disk,
    "-device", "ide-hd,drive=d0,bus=sata.0",
    "-chardev", f"socket,id=pic,path={SOCK},server=on,wait=off",
    "-device", "isa-serial,chardev=pic,iobase=0x2f8,irq=3"])

def plug():
    for _ in range(50):
        try:
            s = socket.socket(socket.AF_UNIX)
            s.connect(SOCK)
            return s
        except OSError:
            time.sleep(0.1)
    sys.exit("no serial port")

pic = plug()
noise = [b for b in range(256) if b not in b"@hj"]
random.seed(2)
sent, seen, at, end = [], [], 0, time.time() + 240

def slowly(data, step=16):
    # not faster than 19200 baud, as the model of the UART does not wait
    for i in range(0, len(data), step):
        pic.sendall(bytes(data[i:i + step]))
        time.sleep(0.02)

while time.time() < end and q.poll() is None:
    if pic and select.select([pic], [], [], 0.05)[0]:
        for b in pic.recv(256): sent.append(b)
    elif not pic: time.sleep(0.05)
    lines = open(LOG, "rb").read().decode("latin-1").replace("\r", "").split("\n")[:-1]
    for l in lines[at:]:
        seen.append((l, len(sent)))
        w = l.split()
        if w[:1] != ["ASK"]: continue
        if w[1] == "power": pic.sendall(b"@")
        elif w[1] == "copy": pic.sendall(b"h")
        elif w[1] == "reset": pic.sendall(b"j")
        elif w[1] == "noise": slowly(noise * 3)
        elif w[1] == "many": slowly([0x40] * 100)
        elif w[1] == "damaged": slowly(random.choices(noise, k=500) + [0x68])
        elif w[1] == "gone": pic.close(); pic = None
        elif w[1] == "back": pic = plug()
    at = len(lines)
q.kill()
print("\n".join(f"{n:3} {l}" for l, n in seen))
print("the PIC got", sent)

bad = 0
def check(name, got, want):
    global bad
    ok = got == want
    bad += not ok
    print("ok" if ok else "NOT OK", name, "" if ok else f"{got!r}, not {want!r}")
def line(start):
    return next((l[len(start):].strip() for l, _ in seen if l.startswith(start)), None)

check("without the driver a command fails", (line("NODRIVER ") or "")[-4:], "rc 1")
check("and a button does nothing", line("NODRIVER-EVENTS"), "0")
check("start", line("START"), "rc 0")
for c in 76, 77, 80, 81, 84, 85, 86, 87, 88, 89:
    check(f"pic_raw {c}", line(f"RAW {c}"), "rc 0")
for e, want in ("power", "power 1"), ("copy", "copy 2"), ("reset", "reset 3"), ("noise", "reset 3"), \
        ("many", "power 4"), ("damaged", "copy 5"), ("gone", "copy 5"), ("back", "copy 5"):
    check("after " + e, line(f"AFTER {e}:"), want)
check("a PIC that is gone cannot be told", line("BEEP gone"), "rc 0")
check("a PIC that is back", line("BEEP back"), "rc 0")
check("all that was sent", sent, [77, 81, 76, 77, 80, 81, 84, 85, 86, 87, 88, 89, 80, 80, 89, 76])
check("stop", (line("STOP") or "")[:4], "rc 0")
check("the button turns the NAS off", line("POWEROFF"), "")
check("the end", line("END"), "")
sys.exit(bad != 0)
