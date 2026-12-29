"""guest.py: a NAS with 64 MB in QEMU, and what the tests do with it.

From the environment: W (a directory for the test, with key and otherkey),
KERNEL, IRD, QEMU, QEMU_ARGS, SMBCLIENT, PORT (the first of three)."""
import os, re, shlex, subprocess, sys, time

E = os.environ
W = E["W"]
PORT = int(E.get("PORT", "18201"))
SMB = shlex.split(E.get("SMBCLIENT", "smbclient"))
bad = 0
t0 = time.time()

def check(name, got, want=True):
    global bad
    ok = got == want
    bad += not ok
    print(f"{time.time() - t0:6.0f} {'ok' if ok else 'NOT OK'} {name}" + ("" if ok else f": {got!r}, not {want!r}"), flush=True)
    return ok

def done():
    print("failed:", bad)
    sys.exit(bad != 0)

class Guest:
    n = 0

    def __init__(self, disk=None, user="administrator"):
        self.disk, self.user, self.q = disk, user, None

    def start(self, args=""):
        self.kill()
        Guest.n += 1
        self.log = f"{W}/boot{Guest.n}.log"
        a = shlex.split(E.get("QEMU", "qemu-system-ppc")) + shlex.split(E.get("QEMU_ARGS", ""))
        # With the usual 1 GB of translated code, the zeros for a page that has held
        # many programs take QEMU minutes, and the guest stands still.
        a += ["-accel", "tcg,tb-size=32", "-M", "pegasos2", "-cpu", "750cxe_v3.1b", "-m", "64", "-display", "none",
              "-serial", "file:" + self.log, "-monitor", "none", "-no-reboot",
              "-kernel", E["KERNEL"], "-initrd", E["IRD"],
              "-append", "console=ttyS0 panic=1 loglevel=4 " + args,
              "-device", "sii3112,id=sata", "-device", "e1000,netdev=n0", "-netdev",
              "user,id=n0," + ",".join(f"hostfwd=tcp:127.0.0.1:{PORT + i}-:{p}" for i, p in enumerate((22, 6000, 445)))]
        if self.disk:
            a += ["-drive", f"if=none,id=d0,format=raw,cache=writeback,file={self.disk}", "-device", "ide-hd,drive=d0,bus=sata.0"]
        self.q = subprocess.Popen(a, stdin=subprocess.DEVNULL)

    def text(self):
        return open(self.log, "rb").read().decode("latin-1").replace("\r", "") if os.path.exists(self.log) else ""

    def said(self, what, seconds=120):
        end = time.time() + seconds
        while time.time() < end:
            m = re.search(what, self.text(), re.M)
            if m: return m
            if self.q.poll() is not None: break
            time.sleep(0.5)
        return re.search(what, self.text(), re.M)

    def ssh_args(self, user=None, key="key", opts=()):
        a = ["ssh", "-F", "/dev/null", "-p", str(PORT), "-i", f"{W}/{key}", "-o", "IdentitiesOnly=yes",
             "-o", "UserKnownHostsFile=" + W + "/known", "-o", "StrictHostKeyChecking=accept-new",
             "-o", "ConnectTimeout=15", "-o", "LogLevel=ERROR"]
        for o in opts or ("BatchMode=yes",): a += ["-o", o]
        return a + [(user or self.user) + "@127.0.0.1"]

    def ssh(self, cmd, data=b"", seconds=100, **k):
        try:
            r = subprocess.run(self.ssh_args(**k) + [cmd], input=data, capture_output=True, timeout=seconds)
        except subprocess.TimeoutExpired:
            return 255, "timeout"
        return r.returncode, (r.stdout + r.stderr).decode("latin-1").strip()

    def up(self, seconds=120, **k):
        end = time.time() + seconds
        while time.time() < end and self.q.poll() is None:
            r, o = self.ssh("echo up", b"", 20, **k)
            if r == 0: return True
            if "Permission denied" in o or "HOST IDENTIFICATION" in o: print(o); return False
            time.sleep(1)
        return False

    def ended(self, seconds=90):
        # the RTAS of this machine says yes to a reset and does nothing
        end = time.time() + seconds
        while time.time() < end:
            # and a halt would leave the power on
            if "reboot: System halted" in self.text(): return False
            if self.q.poll() is not None: return True
            if "rtas: system-reboot returned" in self.text():
                self.kill()
                return True
            time.sleep(0.5)
        return False

    def kill(self):
        if self.q and self.q.poll() is None:
            self.q.kill()
            self.q.wait()

    def smb(self, share, who, cmd, *more):
        open(f"{W}/smbc.conf", "a").close()
        r = subprocess.run(SMB + ["-s", f"{W}/smbc.conf", f"//127.0.0.1/{share}", "-p", str(PORT + 2), "-t", "60",
                           "-U", who, "-m", "SMB3_11", "-c", cmd, *more], capture_output=True, stdin=subprocess.DEVNULL, cwd=W)
        return r.returncode, (r.stdout + r.stderr).decode("utf-8", "replace")

def sha(path):
    import hashlib
    return hashlib.sha256(open(path, "rb").read()).hexdigest()

def install(g, root, erase="ERASE"):
    """A disk without anything on it, from the rescue system."""
    r, o = g.ssh(f"nas-setup /dev/sda {erase}", b"", 200, user="root")
    if not check("nas-setup", r, 0): print(o)
    return reinstall(g, root)

def reinstall(g, root):
    r, o = g.ssh(f"nas-install {sha(root)}", open(root, "rb").read(), 200, user="root")
    if not check("nas-install", r, 0): print(o)
    return r == 0
