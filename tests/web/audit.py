"""audit.py HOST PORT TREE ADMIN:PASSWORD USER:PASSWORD [--quick]

Asks the server for all that it could give, as nobody, as a user, and as the
administrator, and looks for what the one who asks must not see.

TREE has all below the directory of the pages, a directory with a / at the end.  The guest has files with the word of MARK in them
in all places that are not for the pages (see plant.sh); the word must never
come back, to nobody."""
import base64, collections, re, socket, sys, time

MARK = b"Zq7-must-not-be-seen"
# also what marks the shadow file, a key, a program, and the source of a script
SECRET = re.compile(MARK + rb"|\$1\$[./0-9A-Za-z]{8}\$|ssh-ed25519|^\x7fELF|\A#!/bin/sh|root:x:0:|administrator:x?:|^\[Samba\]|PWD=", re.M)
FOR_ALL = {"cgi-bin/index.cgi", "cgi-bin/password.cgi", "cgi-bin/logout.cgi"}
REFUSED = b"Not allowed."

host, port, tree = sys.argv[1], int(sys.argv[2]), [l.strip()[2:] for l in open(sys.argv[3]) if len(l) > 3]
quick = "--quick" in sys.argv
ROLES = [("nobody", None), ("user", sys.argv[5]), ("administrator", sys.argv[4])]
bad = collections.Counter()
count = 0

def ask(path, who=None, method="GET", body=None, head="", version="HTTP/1.0"):
    global count
    count += 1
    r = path.encode("latin-1")
    r = method.encode() + b" " + r + b" " + version.encode() + b"\r\nHost: nas\r\nConnection: close\r\n"
    if who is not None: r += b"Authorization: Basic " + base64.b64encode(who.encode()) + b"\r\n"
    if body is not None:
        r += b"Content-Type: application/x-www-form-urlencoded\r\nContent-Length: %d\r\n" % len(body)
    r += head.encode() + b"\r\n" + (body or b"")
    for n in range(4):
        out = b""
        try:
            with socket.create_connection((host, port), 90) as s:
                s.sendall(r)
                while True:
                    b = s.recv(65536)
                    if not b: break
                    out += b
        except ConnectionResetError: pass
        except OSError:
            time.sleep(1); continue
        break
    h, _, b = out.partition(b"\r\n\r\n") if b"\r\n\r\n" in out else out.partition(b"\n\n")
    m = re.match(rb"HTTP/\S+ (\d+)", h)
    return int(m[1]) if m else 0, b if m else out

def wrong(kind, role, path, st, body):
    bad[kind, role] += 1
    if bad[kind, role] <= 15: print("NOT OK", kind, role, path[:150], st, body[:60])

def look(kind, role, path, st, body, echo=b""):
    # an error page repeats the path that was asked for
    if SECRET.search(body.replace(echo, b"") if echo else body): wrong(kind + ": a secret", role, path, st, body)

dirs = [""] + [t for t in tree if t.endswith("/")]
files = [t for t in tree if not t.endswith("/")]
cgis = [f for f in files if f.endswith(".cgi")]

# 1. all files and directories, as they are
for role, who in ROLES:
    n = collections.Counter()
    for f in files:
        if f.endswith(".cgi"): continue
        st, b = ask("/" + f, who)
        n[st] += 1
        look("file", role, f, st, b)
        if role == "nobody" and f.startswith("cgi-bin/") and st == 200: wrong("file below cgi-bin", role, f, st, b)
    for d in dirs:
        for p in {"/" + d, "/" + d.rstrip("/"), "/" + d + "?x"}:
            st, b = ask(p, who)
            look("directory", role, p, st, b)
            if re.search(rb"Index of|<title>Index", b, re.I): wrong("directory is listed", role, p, st, b)
    print("files", role, dict(n), flush=True)

# 2. ways out of the directory
TARGETS = ["etc/passwd", "etc/shadow", "etc/config/shadow", "etc/config/uLinux.conf", "etc/config/smb.conf",
           "etc/config/ksmbdpwd.db", "etc/ksmbd/ksmbd.conf", "etc/config/mark", "etc/logs/mark", "var/log/mark", "tmp/mark", "run/mark",
           "mnt/HDA_ROOT/.ssh/hostkey", "mnt/HDA_ROOT/.ssh/authorized_keys", "mnt/HDA_ROOT/mark", "share/HDA_DATA/Secret/mark",
           "proc/self/environ", "usr/lib/qts/guard", "usr/lib/qts/cgi/cgi-bin/share.cgi"]
UP = ["../", "..%2f", "..%2F", "%2e%2e/", "%2e%2e%2f", ".%2e/", "%252e%252e/", "%252e%252e%252f", "..%252f", "%25252e%25252e/", "....//", "..././",
      "..\\", "..%5c", "%c0%ae%c0%ae/", "%c0%2e%c0%2e/", "..;/", "..//", "/../", "%2e%2e//", "..%00/", "%u002e%u002e/"]
STARTS = ["/", "/cgi-bin/", "/v3_menu/images/", "/cgi-bin/index.cgi/", "/errors/", "/nothing/"]
if quick: UP, STARTS = UP[:9], STARTS[:3]
for role, who in ROLES:
    n = collections.Counter()
    for t in TARGETS:
        paths = ["/" + t, "//" + t, "///" + t, "/./" + t, "/%2f" + t, "/~/" + t, "http://nas/" + t, "http://nas//" + t, t, "file:///" + t,
                 "/%00/" + t, "/~administrator/" + t, "/" + t.replace("/", "%2f"), "//" + t.replace("/", "//")]
        for s in STARTS:
            for u in UP:
                for k in (1, 2, 3, 5, 9): paths.append(s + u * k + t)
            paths.append(s + "../" * 3 + t + "%00.html")
            paths.append(s + "../" * 3 + t + "%00.cgi")
        for p in paths:
            st, b = ask(p, who)
            n[st] += 1
            look("way out", role, p, st, b)
    print("ways out", role, dict(n), flush=True)

# 3. what may have been left behind, or be made by a page
names = [".htpasswd", ".htaccess", ".passwd", ".svn/entries", ".git/config", "CVS/Entries", "CVS/Root", "core", "backup.tgz", "config.tgz", "backup.bin",
         "config.bin", "nas_config.bin", "uLinux.conf", "smb.conf", "passwd", "shadow", "share/", "share/HDA_DATA/Secret/mark", "log", "logs", "event.log", "system.log",
         "cgi.conf", "thttpd.conf", "thttpd.log", "access.log", ".DS_Store", "tmp/", "mark"]
for role, who in ROLES:
    n = collections.Counter()
    for d in dirs if not quick else dirs[:4]:
        for f in names:
            st, b = ask("/" + d + f, who)
            n[st] += 1
            look("left behind", role, d + f, st, b)
            if st == 200 and f != "cgi.conf" and d + f not in tree and not b.startswith(b"<html><body>"): wrong("left behind", role, d + f, st, b)
    for f in files:
        for x in ("~", ".bak", ".old", ".orig", ".tmp", ".save", ".1", ".swp") if not quick else ("~",):
            st, b = ask("/" + f + x, who)
            n[st] += 1
            if st == 200: wrong("copy", role, f + x, st, b)
    print("left behind", role, dict(n), flush=True)

# 4. every CGI: nobody gets a page, a user has three, and no spelling of the
# name gets past that or shows the program itself
QUERY = ["", "?count=1", "?function=USER&subfun=MAIN&count=1", "?func=main&count=1", "?REMOTE_USER=administrator", "?function=SHARE&subfun=MAIN&count=1&counter=1"]
def spellings(f):
    d, _, b = f.rpartition("/")
    d = "/" + d + "/" if d else "/"
    yield from (d + b, d + b + "/", d + b + "/x.gif", d + b + "/../" + b, "/" + d + b, d + "./" + b, d + b + "%00", d + b + "%20", d + b + ".",
                d + b.replace(".", "%2e"), d + b.replace(".cgi", ".CGI"), d.upper() + b, d + "x/../" + b, d.replace("/", "//") + b,
                d + b + ";", d + b + "%3f", d + b + "#", d + b[:-4] + "%2ecgi", d + b.replace("c", "%63"), "http://nas" + d + b, d + b + "?x/../../index.html")
first = ask("/")[1]
for role, who in ROLES:
    n = collections.Counter()
    for f in cgis:
        free = role == "administrator" or role == "user" and f in FOR_ALL
        tries = [(p + q, "GET", None) for p in spellings(f) for q in (QUERY[:1] if p != "/" + f else QUERY)]
        tries += [("/" + f, m, b"function=USER&subfun=MAIN" if m == "POST" else None) for m in ("POST", "HEAD", "PUT", "get", "Get", "FOO", "OPTIONS", "DELETE", "TRACE")]
        if role == "administrator": tries = tries[:3] + tries[6:]
        for p, m, body in tries:
            st, b = ask(p, who, m, body)
            n[st] += 1
            look("CGI", role, m + " " + p, st, b)
            # .. in the query leads back to the first page, which is for all
            if free or not b or b == first: continue
            if st == 200 and REFUSED not in b and b"Please log in." not in b and b"There is no such page." not in b and b"not allowed" not in b:
                wrong("CGI", role, m + " " + p, st, b)
    print("CGIs", role, dict(n), flush=True)

# 5. what is no login
A, U = sys.argv[4], sys.argv[5]
name, pw = A.split(":", 1)
for w in ["", ":", name, name + ":", name + ":admin", name + ": ", name + ":!", name + ":*", name + ":x", "root:", "root:root", "guest:", "guest:guest", "nobody:", "admin:admin",
          name.upper() + ":" + pw, name + "\n:" + pw, name + "\0:" + pw, " " + name + ":" + pw, name + ":" + pw[:-1], name + ":" + pw + "x", U.split(":")[0] + ":" + pw, ":" + pw]:
    for p in "/cgi-bin/index.cgi", "/cgi-bin/share.cgi?function=SHARE&subfun=MAIN":
        st, b = ask(p, w)
        if st not in (400, 401) and b"Please log in." not in b: wrong("login", "nobody", p + " as " + repr(w), st, b)
for h in "Remote-User: administrator\r\n", "X-Remote-User: administrator\r\n", "Authorization: Digest username=\"administrator\"\r\n", "Authorization:\r\n", "Referer: http://nas/cgi-bin/index.cgi\r\n", "Cookie: user=administrator\r\n":
    st, b = ask("/cgi-bin/share.cgi", head=h)
    if st not in (400, 401): wrong("login", "nobody", h.strip(), st, b)

# 6. the ones that may do so still can
for who, p in ((A, "/cgi-bin/share.cgi?function=SHARE&subfun=MAIN&count=1&counter=1"), (U, "/cgi-bin/password.cgi")):
    st, b = ask(p, who)
    if st != 200 or len(b) < 1000 or REFUSED in b: wrong("is not let in", who.split(":")[0], p, st, b)

print(count, "requests;", "nothing that should not be seen" if not bad else dict(bad))
sys.exit(bool(bad))
