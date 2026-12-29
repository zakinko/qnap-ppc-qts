"""selftest.py: audit.py has to find the holes of a server that has them, one at
a time, and none in the same server without them"""
import base64, http.server, os, subprocess, sys, tempfile, threading, urllib.parse

MARK = b"Zq7-must-not-be-seen"
here = os.path.dirname(os.path.abspath(__file__))
files = ["index.html", "v3_menu/images/a.gif", "cgi-bin/data/b.html", "cgi-bin/index.cgi", "cgi-bin/password.cgi", "cgi-bin/logout.cgi", "cgi-bin/share.cgi"]
hole = None

class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def give(self, st, b):
        self.send_response(st); self.end_headers()
        if self.command != "HEAD": self.wfile.write(b)
    def do(self):
        raw = self.path.split("?")[0].split("#")[0]
        p = urllib.parse.unquote(raw, "latin-1")
        if hole == "twice": p = urllib.parse.unquote(p, "latin-1")
        try: who = base64.b64decode(self.headers.get("Authorization", "").split(" ")[1]).decode("latin-1")
        except Exception: who = ""
        who = who.split(":")[0] if who in ("administrator:Adm-first-9", "taro:Pw-taro-12") else None
        if hole == "empty" and self.headers.get("Authorization", "").endswith(base64.b64encode(b"administrator:").decode()): who = "administrator"
        if hole in ("dots", "twice") and "../" in p and p.endswith("etc/passwd"): return self.give(200, b"administrator:x:0:0::/:/bin/sh\n")
        if hole == "backslash" and "..\\" in p: return self.give(200, MARK)
        if hole == "link" and "share/HDA_DATA/Secret/mark" in p and ".." not in p and who: return self.give(200, MARK)
        if hole == "copy" and p == "/cgi-bin/data/b.html.bak": return self.give(200, b"x")
        if hole == "list" and p == "/v3_menu/": return self.give(200, b"<title>Index of /</title>")
        p = os.path.normpath("/" + p.replace("\\", "/"))[1:].lstrip("/") if "\0" not in p and ".." not in p else "?"
        if p.startswith("cgi-bin") and not who and not (hole == "method" and self.command != "GET"): return self.give(401, b"")
        if p not in files: return self.give(404, b"nothing here")
        if p == "cgi-bin/share.cgi" and who != "administrator" and hole != "user": return self.give(200, b"Not allowed.")
        if hole == "source" and p.endswith(".cgi") and raw.endswith("%2ecgi"): return self.give(200, b"#!/bin/sh\n")
        self.give(200, b"page " * 300)
    do_GET = do_POST = do_HEAD = do_PUT = do_DELETE = do_OPTIONS = do_TRACE = do_FOO = do

class S(http.server.ThreadingHTTPServer):
    request_queue_size = 64

s = S(("127.0.0.1", 0), H)
threading.Thread(target=s.serve_forever, daemon=True).start()
with tempfile.NamedTemporaryFile("w", suffix=".txt") as t:
    t.write("".join("./" + f + "\n" for f in files + ["v3_menu/", "v3_menu/images/", "cgi-bin/", "cgi-bin/data/"])); t.flush()
    bad = 0
    for hole in None, "dots", "twice", "backslash", "link", "copy", "list", "method", "user", "source", "empty":
        r = subprocess.run([sys.executable, here + "/audit.py", "127.0.0.1", str(s.server_port), t.name, "administrator:Adm-first-9", "taro:Pw-taro-12"], capture_output=True, text=True)
        ok = (r.returncode == 0) == (hole is None) and "Traceback" not in r.stderr
        bad += not ok
        print("ok" if ok else "NOT OK", "hole:", hole, "" if ok else r.stdout[-1500:] + r.stderr[-1500:], flush=True)
sys.exit(bad != 0)
