"""vm.py ROOT: the way from a NAS without a disk to one that serves files, what
is still there when parts of it are broken, and that nothing is lost on the way
down.  With programs of the base in the place of those of QNAP."""
import os, struct, subprocess, sys, time
from guest import *

root = sys.argv[1]
disk = f"{W}/disk.img"

def rescue(g, why):
    if not check("rescue: ssh with the key", g.up(user="root")):
        print(g.text()[-3000:]); return
    r, o = g.ssh("cat /why", user="root")
    check("rescue: says why", why in o or o)

print("== no disk")
g = Guest()
g.start()
rescue(g, "no disk")
check("another key", "Permission denied (publickey)" in g.ssh("id", user="root", key="otherkey")[1])
for u in "root", "administrator", "admin", "guest":
    r, o = g.ssh("id", user=u, key="none", opts=("PreferredAuthentications=none,password,keyboard-interactive", "NumberOfPasswordPrompts=0"))
    check(f"no password is asked of {u}", "Permission denied (publickey)" in o or o)
r, o = g.ssh("netstat -ltnu 2> /dev/null | awk 'NR > 2 { print $1, $4 }' | sort -u; cut -d: -f1,2 /etc/shadow; ps | grep -c [g]etty", user="root")
print(o)
check("only ssh listens, root is locked, and no console", [l for l in o.split("\n") if not l.endswith(":22")], ["root:!", "0"])
r, o = g.ssh("free | awk '/Mem/ { print $7 }'", user="root")
print("available kB:", o)
check("nas-setup without a disk", g.ssh("nas-setup /dev/sda ERASE", user="root")[0], 1)
g.ssh("reboot", user="root")
check("reboot", g.ended())

print("== an empty disk")
with open(disk, "wb") as f: f.truncate(3 << 30)
g = Guest(disk)
g.start()
rescue(g, "no partition")
for a in "/dev/sda", "/dev/sda yes", "/dev/sdb ERASE", "/dev/mtd0 ERASE":
    check(f"nas-setup {a} is refused", g.ssh("nas-setup " + a, user="root")[0], 1)
check("nas-install without a partition", g.ssh("nas-install " + "0" * 64, b"x", user="root")[0], 1)
install(g, root)
check("the disk is not empty now", "ERASE-ALL-DATA" in g.ssh("nas-setup /dev/sda ERASE", user="root")[1])
check("an image with another sum", g.ssh("nas-install " + "0" * 64, b"x" * 100000, user="root")[0], 1)
g.ssh("reboot", user="root")
check("reboot", g.ended())

def whole(g, name="done without pic"):
    ok = check("ssh", g.up())
    ok = check("services: " + name, bool(g.said("^" + name + "$", 150))) and ok
    if not ok: print(g.text()[-3000:])
    print(g.ssh("cat /run/rc.state")[1])
    return ok

print("== the first start")
g.start()
whole(g)
r, o = g.ssh("awk '{ print $1, $2 }' /run/rc.state")
# the pegasos2 has no second serial port for the PIC
check("the order", o.split("\n"), ["volume ok", "pages ok", "smb ok", "pic FAILED", "done without"])
r, o = g.ssh("cut -d: -f1,2 /etc/shadow | grep -v ':[!*]'")
check("nobody has a password", o, "")
check("a short password is refused", g.ssh("nas-password administrator", b"short\n")[0], 1)
check("the password of the administrator", g.ssh("nas-password administrator", b"Adm-first-9\n"), (0, ""))
check("no login with it by ssh", "Permission denied (publickey)" in g.ssh("id", key="none", opts=("PreferredAuthentications=password", "NumberOfPasswordPrompts=0"))[1])
g.ssh("mkdir -p -m 777 /share/HDA_DATA/Work; adduser -D -H taro; nas-password taro", b"Pw-taro-12\n")
g.ssh("""cat >> /etc/config/smb.conf <<C
[Work]
path = /share/HDA_DATA/Work
valid users = administrator,taro
write list = administrator,taro
C""")
time.sleep(3)
data = os.urandom(24 << 20)
open(f"{W}/up", "wb").write(data)
r, o = g.smb("Work", "taro%Pw-taro-12", "put up a.bin")
if not check("SMB", r, 0): print(o)
check("SMB with a wrong password", g.smb("Work", "taro%x", "ls")[0], 1)

def down(g, how):
    # what was just written has to be there, and nothing left to repair
    g.smb("Work", "taro%Pw-taro-12", "put up last.bin")
    g.ssh(how)
    check(how, g.ended())
    check("the way down was clean", bool(g.said("^rc.stop: clean", 1)))
    print("\n".join(l for l in g.text().split("\n") if "rc.stop" in l))

def same(g):
    r, o = g.ssh("cd /share/HDA_DATA/Work; sha256sum < a.bin; sha256sum < last.bin")
    check("the files are the same", o.replace(" ", "").replace("-", "").split("\n"), [sha(f"{W}/up")] * 2)
    check("no journal had to be read again", g.ssh("dmesg | grep -c 'recovery complete'")[1], "0")

for how in "poweroff", "reboot", "halt":
    print("==", how)
    down(g, how)
    g.start()
    whole(g)
    same(g)
    check("the password is still that one", g.smb("Work", "taro%Pw-taro-12", "ls")[0], 0)

print("== the pages hang, and the one for the PIC is gone")
g.ssh("cp /etc/init.d/thttpd.sh /etc/init.d/keep; printf '#!/bin/sh\\nsleep 1000\\n' > /etc/init.d/thttpd.sh; mv /etc/init.d/pic.sh /etc/init.d/pic.keep")
down(g, "poweroff")
g.start()
t = time.time()
check("ssh", g.up())
check("before the time for the pages is over", g.said("^pages", 1), None)
check("SMB comes after it", bool(g.said("^smb ok", 150)))
check("and says so", bool(g.said("^done without pages pic$", 60)))
same(g)
g.ssh("mv /etc/init.d/keep /etc/init.d/thttpd.sh; mv /etc/init.d/pic.keep /etc/init.d/pic.sh")
down(g, "poweroff")

def poke(at, what):
    with open(disk, "r+b") as f:
        f.seek(at); f.write(what)
def part(i):
    with open(disk, "rb") as f: m = f.read(512)
    return struct.unpack_from("<II", m, 446 + 16 * i + 8)[0] * 512

print("== the volume is broken")
with open(disk, "rb") as f:
    f.seek(part(2)); keep = f.read(1 << 20)
poke(part(2), os.urandom(1 << 20))
g.start()
check("ssh", g.up())
check("the services say so", bool(g.said("^done without volume", 150)))
check("SMB does not serve an empty directory", g.smb("Work", "taro%Pw-taro-12", "ls")[0], 1)
g.ssh("poweroff"); check("poweroff", g.ended())
poke(part(2), keep)

print("== rescue on demand, and a root that is broken")
g.start("rescue")
rescue(g, "asked for")
R = "mount /dev/sda1 /disk && cd /disk && "
r, o = g.ssh(R + "dd if=/dev/urandom of=root.sqsh bs=1 seek=3000000 count=1 conv=notrunc 2>/dev/null; cd /; umount /disk; reboot", user="root")
check("reboot", g.ended())
g.start()
rescue(g, "root.sqsh is damaged")
check("the settings are still there", "over" in g.ssh(R + "ls .over/etc; ls -a; cd /; umount /disk", user="root")[1])
reinstall(g, root)
reinstall(g, root)
g.ssh(R + "dd if=/dev/zero of=x bs=1M count=1; cp root.sqsh y; rm root.sqsh; head -c 5000000 y > root.sqsh; cd /; umount /disk; reboot", user="root", seconds=60)
check("reboot", g.ended())
print("== half of a new root: the old one starts")
g.start()
whole(g)
check("it says so", bool(g.said("^boot: root.sqsh is damaged", 1)))
same(g)
check("the password is still that one", g.smb("Work", "taro%Pw-taro-12", "ls")[0], 0)
down(g, "poweroff")

print("== the table of partitions is gone")
poke(0, bytes(512))
g.start()
rescue(g, "no partition")
check("what is behind it counts as something", "ERASE-ALL-DATA" in g.ssh("nas-setup /dev/sda ERASE", user="root")[1])
g.kill()
print("== a disk that is not one of ours")
poke(0, os.urandom(4 << 20))
g.start()
rescue(g, "no partition")
g.kill()
done()
