"""danger.py ADMIN-PASSWORD: press the buttons that format, back up and reset,
on the NAS that full.py left with STAY=1, and see what is there afterwards."""
import base64, os, sys, time, urllib.error, urllib.parse, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + "/../boot")
from guest import *

A = "administrator:" + sys.argv[1]
g = Guest()

def page(path, form=None, who=A):
    r = urllib.request.Request(f"http://127.0.0.1:{PORT + 1}/{path}", urllib.parse.urlencode(form).encode() if form else None)
    r.add_header("Authorization", "Basic " + base64.b64encode(who.encode()).decode())
    try:
        with urllib.request.urlopen(r, timeout=90) as a: return a.status, len(a.read())
    except urllib.error.HTTPError as e: return e.code, 0
    except OSError as e: return 0, str(e)

def sh(cmd): return g.ssh(cmd)[1]
PAGES = "cd /home/httpd; find . -type f | sort | xargs sha256sum | sha256sum; find . | wc -l"
DATA = "cd /share/HDA_DATA; find Work Private -type f | sort | xargs sha256sum; mount | grep -c /dev/sda; dd if=/dev/sda bs=512 count=1 2>/dev/null | sha256sum"
CONF = "cd /etc/config; sha256sum passwd shadow group smb.conf ksmbdpwd.db"
pages, data, conf = sh(PAGES), sh(DATA), sh(CONF)
print(data); print(conf)

D = "cgi-bin/device.cgi?count=1&"
M = "cgi-bin/misc/misc.cgi?"
S = dict(function="DEVICE", subfun="SATA_DISK", SATA_Disk="1")
def usb(name): return dict(function="DEVICE", subfun=name + "_DISK", USB_Disk="1", E_SATA_Disk="1", usb_disk_select="1", e_sata_select="1")
steps = [(f"SATA_{b}", D + f"SATA_{b}=", dict(S)) for b in ("FORMAT", "FORMAT_STOP", "CHECK", "CHECK_STOP", "FINDER", "FINDER_STOP")]
steps += [("SATA_FORMAT, in the address", f"cgi-bin/device.cgi?function=DEVICE&subfun=SATA_DISK&SATA_Disk={n}&SATA_FORMAT=&YES=", None) for n in range(3)]
steps += [(f"USB_DISK_{b}", D + f"USB_DISK_{b}=", usb("USB")) for b in ("FORMAT", "EJECT", "QRAID1_RECOVER")]
steps += [(f"E_SATA_{b}", D + f"E_SATA_{b}=", usb("E_SATA")) for b in ("FORMAT", "EJECT", "QRAID1_RECOVER")]
steps += [(f"BACKUP {t}", M + "func=sr_main_ok&counter=1&BACKUP=", dict(br_type=t)) for t in ("127", "1", "2", "64")]
steps += [("RESTORE", M + "func=sr_main_ok&counter=1&RESTORE=", dict(br_type="127")),
          ("LOGO_PIC_REPLACE", M + "count=1&LOGO_PIC_REPLACE=", dict(func="logo_main_ok", LOGO_BUTTON="1")),
          ("UPDATE", "cgi-bin/misc.cgi?count=1&UPDATE=", dict(function="MISC", subfun="UPDATE")),
          ("UPDATE_NOW", "cgi-bin/misc.cgi?function=MISC&subfun=UPDATE_NOW&count=1", None),
          ("UPDATE_DONE", "cgi-bin/misc.cgi?function=MISC&subfun=UPDATE_DONE&count=1", None),
          ("save settings, old", "cgi-bin/misc.cgi?function=MISC&subfun=BACKUP&count=1", None)]
for name, path, form in steps:
    r = page(path, form)
    time.sleep(2)
    print(name, r)
    check(name + ": the shares and the table are the same", sh(DATA), data)
    check(name + ": the users are the same", sh(CONF), conf)
    check(name + ": nothing new below the pages", sh(PAGES), pages)
print(sh("ps; find / -xdev -newer /run/rc.state -type f 2>/dev/null; ls -la /tmp /run; tail -n 40 /var/log/rc.log; dmesg | tail -n 5"))
print("== RESET")
print(page(M + "func=reset_main_ok&counter=1&RESET=", dict(br_type="127")))
time.sleep(10)
check("RESET: the shares and the table are the same", sh(DATA), data)
check("RESET: nothing new below the pages", sh(PAGES), pages)
for p in "admin", "", "administrator", "guest": check(f"RESET: administrator:{p} is no login", page("cgi-bin/index.cgi", None, "administrator:" + p)[0], 401)
check("RESET: guest:guest is no login", page("cgi-bin/index.cgi", None, "guest:guest")[0], 401)
print("the page with the password from before:", page("cgi-bin/index.cgi"))
print(sh(CONF)); print(sh("cut -d: -f1,2 /etc/shadow | cut -c1-20; cat /etc/config/smb.conf | grep -A3 '^\\['; ls -la /etc/config"))
done()
