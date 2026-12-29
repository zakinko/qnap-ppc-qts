"""full.py ROOT: the whole way with the pages of QNAP: an empty disk, the first
passwords, users and shares made with the pages, SMB, a restart by the page, and
everything again.  The environment is that of tests/boot/guest.py, and STAY=1
leaves the NAS running for audit.py."""
import base64, os, re, subprocess, sys, time, urllib.parse, urllib.request, urllib.error
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + "/../boot")
from guest import *

root = sys.argv[1]
disk = f"{W}/disk.img"
ADMIN, TARO, JIRO = "Adm-first-9", "Pw-taro-12", "Pw-jiro-34"
B = f"http://127.0.0.1:{PORT + 1}/"

def page(path, who=None, seconds=120, **form):
    r = urllib.request.Request(B + path, urllib.parse.urlencode(form).encode() if form else None)
    if who: r.add_header("Authorization", "Basic " + base64.b64encode(who.encode()).decode())
    try:
        with urllib.request.urlopen(r, timeout=seconds) as a: return a.status, a.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e: return e.code, ""
    except OSError as e: return 0, str(e)

A = "administrator:" + ADMIN
def user(name, pw):
    return page("cgi-bin/security.cgi?count=1&OK=", A, function="USER", subfun="NEW", USERNAME="", NAME=name, PASSWD=pw, VERIFY=pw)
def share(name):
    return page("cgi-bin/share.cgi?count=1&CREATE_DIR_YES=", A, function="SHARE", subfun="NEW", SHARE_NEW_CREATE="CREATE",
                LANG="", CHECK_ACCESS="", PATH="/" + name, SET_FULL_ACCESS="SET", sharename=name, COMMENT="", h_name="0", s_guest="",
                OLD_NAME="", GUEST_ACCESS="", user="", GROUP="", autopath="hand")

def whole(g):
    check("ssh", g.up())
    if not check("the services", bool(g.said("^done without pic$", 200))): print(g.text()[-3000:])
    r, o = g.ssh("cat /run/rc.state; tail -n 30 /var/log/rc.log; free | sed -n 2,3p; cat /proc/meminfo | grep -E 'MemAvail|SwapFree'")
    print(o)

print("== an empty disk")
with open(disk, "wb") as f: f.truncate(3 << 30)
g = Guest(disk)
g.start()
check("rescue", g.up(user="root"))
print(g.ssh("cat /why; grep MemAvail /proc/meminfo", user="root")[1])
install(g, root)
g.ssh("reboot", user="root")
check("reboot", g.ended())

print("== the first start")
g.start()
whole(g)
for p in "admin", "", "administrator", "guest": check(f"page: administrator:{p}", page("cgi-bin/index.cgi", "administrator:" + p)[0], 401)
check("page: guest:guest", page("cgi-bin/index.cgi", "guest:guest")[0], 401)
check("the password of the administrator", g.ssh("nas-password administrator", ADMIN.encode() + b"\n"), (0, ""))
check("page: the administrator", page("cgi-bin/index.cgi", A)[0], 200)
print("user", [user(*u)[0] for u in (("taro", TARO), ("jiro", JIRO))], "share", [share(s)[0] for s in ("Work", "Private")])
time.sleep(5)
print(g.ssh("cat /etc/config/passwd; cat /etc/config/smb.conf | sed -n '/^\\[/,$p'; ls -la /share/HDA_DATA; mount | grep -v ^cg")[1])
data = os.urandom(24 << 20)
open(f"{W}/up", "wb").write(data)

def smb():
    for n, p in ("taro", TARO), ("administrator", ADMIN), ("jiro", JIRO):
        r, o = g.smb("Work", f"{n}%{p}", f"put up {n}.bin; get {n}.bin down; ls")
        if check(f"SMB: {n} writes and reads", (r, r == 0 and sha(W + "/down")), (0, sha(W + "/up"))) is False: print(o)
        for w in "", "admin", "wrong": check(f"SMB: {n} with {w!r}", g.smb("Work", f"{n}%{w}", "ls")[0], 1)
    for n in "guest%", "guest%guest", "nobody%x", "%": check(f"SMB: {n}", g.smb("Work", n, "ls")[0], 1)
smb()

def state():
    return g.ssh("cd /etc/config; sha256sum passwd shadow group smb.conf ksmbdpwd.db; cd /share/HDA_DATA; find Work Private -type f | sort | xargs sha256sum")[1]

def again(name, how):
    global g
    print("==", name)
    g.ssh("echo last >> /share/HDA_DATA/Work/last")
    before = state()
    how()
    if not check(name, g.ended(150)): g.kill()
    check("the way down was clean", bool(g.said("^rc.stop: clean", 1)))
    print("\n".join(l for l in g.text().split("\n") if "rc.stop" in l))
    g.start()
    whole(g)
    check("users, shares and files are the same", state(), before)
    check("no journal had to be read again", g.ssh("dmesg | grep -c 'recovery complete'")[1], "0")
    check("page: the administrator", page("cgi-bin/index.cgi", A)[0], 200)
    check("page: taro", page("cgi-bin/index.cgi", "taro:" + TARO)[0], 200)
    check("page: the old default", page("cgi-bin/index.cgi", "administrator:admin")[0], 401)
    smb()

def button(name):
    print(page(f"cgi-bin/misc/misc.cgi?count=1&{name}=", A, 30, func="restart_main_ok")[0])
again("the button to restart", lambda: button("RESTART"))
again("the button to shut down", lambda: button("SHUTDOWN"))
print("oom:", g.ssh("dmesg | grep -ci 'out of memory\\|oom'; free")[1])
if E.get("STAY"):
    print("stays, pid", g.q.pid)
else:
    g.ssh("poweroff"); check("poweroff", g.ended(150)); g.kill()
done()
