#!/usr/bin/python3 -I
"""Printers for the Settings page (CUPS command-line tools; JSON out).

  printers.py list                 added printers + state
  printers.py discover             driverless printers nearby (network, AirPrint, USB) not yet added
  printers.py add <uri> <name>     add with the driverless IPP Everywhere model
  printers.py remove <name> | default <name> | test <name> | cancel <name>
Errors: message on stderr, exit 1.
"""
import json
import os
import re
import subprocess
import sys
import time
import urllib.parse

ENV = dict(os.environ, LANG="C", LC_ALL="C")


def run(*cmd, timeout=20):
    r = subprocess.run(cmd, capture_output=True, text=True, env=ENV, timeout=timeout)
    return r.returncode, r.stdout, r.stderr.strip()


def fail(msg):
    print(msg, file=sys.stderr)
    sys.exit(1)


def printers():
    _, out, _ = run("lpstat", "-l", "-p")
    items, cur = [], None
    for line in out.splitlines():
        m = re.match(r"printer (\S+) (?:is (idle)|now (printing)|(disabled))", line)
        if m:
            state = "idle" if m.group(2) else "printing" if m.group(3) else "paused"
            cur = {"name": m.group(1), "state": state, "info": m.group(1), "location": "", "uri": "", "jobs": 0, "default": False}
            items.append(cur)
            continue
        if cur:
            d = re.match(r"\s+Description: (.*)", line)
            if d and d.group(1).strip():
                cur["info"] = d.group(1).strip()
            loc = re.match(r"\s+Location: (.*)", line)
            if loc:
                cur["location"] = loc.group(1).strip()
    _, out, _ = run("lpstat", "-v")
    uris = dict(re.findall(r"device for (\S+): (\S+)", out))
    _, out, _ = run("lpstat", "-d")
    m = re.search(r"destination: (\S+)", out)
    default = m.group(1) if m else ""
    _, out, _ = run("lpstat", "-o")
    for p in items:
        p["uri"] = uris.get(p["name"], "")
        p["default"] = p["name"] == default
        p["jobs"] = sum(1 for l in out.splitlines() if l.startswith(p["name"] + "-"))
    return items


def pretty(uri):
    """dnssd://HP%20LaserJet%20M110._ipp._tcp.local/ -> HP LaserJet M110"""
    host = urllib.parse.urlsplit(uri).netloc or uri
    host = urllib.parse.unquote(host)
    return re.sub(r"\._(ipps?|uscan|printer)\._tcp\.local\.?$", "", host).strip() or uri


def discover():
    try:
        _, out, _ = run("driverless", timeout=15)
    except subprocess.TimeoutExpired:
        out = ""
    added = {p["uri"] for p in printers()}
    seen, found = set(), []
    for uri in out.split():
        name = pretty(uri)
        # The same printer is often announced as ipp and ipps: keep one.
        if uri in added or name in seen:
            continue
        seen.add(name)
        found.append({"uri": uri, "name": name})
    return found


cmd = sys.argv[1] if len(sys.argv) > 1 else "list"
arg = sys.argv[2:]
if cmd == "list":
    print(json.dumps(printers()))
elif cmd == "discover":
    print(json.dumps(discover()))
elif cmd == "add" and len(arg) == 2:
    uri, label = arg
    queue = re.sub(r"[^A-Za-z0-9_-]+", "_", label).strip("_")[:60] or "Printer"
    first = not printers()
    code, _, err = run("/usr/sbin/lpadmin", "-p", queue, "-E", "-v", uri, "-m", "everywhere", "-D", label,
                       "-o", "printer-is-shared=false", timeout=90)
    if code:
        fail("Couldn't add the printer. It may need a driver: try “Other printer…”.\n" + err)
    if first:
        # CUPS may still be settling the new queue; make sure it sticks.
        for _ in range(5):
            run("lpoptions", "-d", queue)
            if any(p["default"] for p in printers()):
                break
            time.sleep(0.5)
    print(json.dumps({"added": queue}))
elif cmd == "remove" and len(arg) == 1:
    code, _, err = run("/usr/sbin/lpadmin", "-x", arg[0])
    code and fail(err or "Couldn't remove the printer.")
elif cmd == "default" and len(arg) == 1:
    code, _, err = run("lpoptions", "-d", arg[0])
    code and fail(err)
elif cmd == "test" and len(arg) == 1:
    page = next((p for p in ("/usr/share/cups/data/testprint", "/usr/share/cups/data/default-testpage.pdf") if os.path.exists(p)), None)
    page or fail("No test page found.")
    code, _, err = run("lp", "-d", arg[0], "-t", "Test page", page)
    code and fail(err)
elif cmd == "cancel" and len(arg) == 1:
    run("cancel", "-a", arg[0])
else:
    fail(__doc__)
