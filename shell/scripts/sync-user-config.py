#!/usr/bin/python3 -I
"""Bring per-user app config in line with the shell's defaults, non-destructively.

Thunar copies its config into ~/.config/Thunar the first time it runs, and a
per-user file replaces the system one entirely. So the shell's custom actions
(Quick Look, Copy Path, Share on Network, …) and the Space shortcut would be
missing (or stale) for anyone who opened Thunar before. This merges them in
(matched by unique-id; the user's own actions are kept) and adds the
Space -> Quick Look shortcut if it isn't set. Prints what changed.
"""
import os
import re
import subprocess
import xml.etree.ElementTree as ET

SYS_UCA = "/etc/xdg/Thunar/uca.xml"
SYS_ACCELS = "/etc/xdg/Thunar/accels.scm"
home = os.path.expanduser("~")
cfg = os.environ.get("XDG_CONFIG_HOME", os.path.join(home, ".config"))
USER_DIR = os.path.join(cfg, "Thunar")
USER_UCA = os.path.join(USER_DIR, "uca.xml")
USER_ACCELS = os.path.join(USER_DIR, "accels.scm")

changed = []


def merge_uca():
    if not os.path.exists(SYS_UCA) or not os.path.exists(USER_UCA):
        return  # no user copy: Thunar uses the system file as-is
    sys_tree, user_tree = ET.parse(SYS_UCA), ET.parse(USER_UCA)
    user_root = user_tree.getroot()
    have = {a.findtext("unique-id") for a in user_root.findall("action")}
    # The stock Thunar example duplicates our "Open Terminal Here"; drop it.
    for a in list(user_root.findall("action")):
        if a.findtext("description") == "Example for a custom action" and "TerminalEmulator" in (a.findtext("command") or ""):
            user_root.remove(a)
            changed.append("removed Thunar's example terminal action")
    mine = {a.findtext("unique-id"): a for a in user_root.findall("action")}
    for a in sys_tree.getroot().findall("action"):
        uid = a.findtext("unique-id")
        if not uid or not uid.startswith("myshell-"):
            continue
        if uid not in have:
            user_root.append(a)
            changed.append(f"added action {a.findtext('name')}")
        elif a.findtext("command") != mine[uid].findtext("command"):
            # The shell's own actions (myshell-*) follow the system copy, e.g.
            # when the shell moved; the user's own actions are never touched.
            user_root.insert(list(user_root).index(mine[uid]), a)
            user_root.remove(mine[uid])
            changed.append(f"updated action {a.findtext('name')}")
    if changed:
        ET.indent(user_tree, space="\t")
        user_tree.write(USER_UCA, encoding="UTF-8", xml_declaration=True)


def merge_accels():
    if not os.path.exists(SYS_ACCELS) or not os.path.exists(USER_ACCELS):
        return
    with open(USER_ACCELS) as f:
        user = f.read()
    with open(SYS_ACCELS) as f:
        wanted = [l for l in f.read().splitlines() if l.startswith("(gtk_accel_path")]
    out = user
    for line in wanted:
        path = re.search(r'"([^"]+)"', line).group(1)
        # Already bound (uncommented) by the user? Leave it.
        if re.search(r'^\(gtk_accel_path "' + re.escape(path) + '"', user, re.M):
            continue
        # Replace a commented-out default for this path, or append.
        pat = re.compile(r'^; \(gtk_accel_path "' + re.escape(path) + r'".*$', re.M)
        out = pat.sub(line, out) if pat.search(out) else out.rstrip("\n") + "\n" + line + "\n"
        changed.append(f"shortcut {path}")
    if out != user:
        with open(USER_ACCELS, "w") as f:
            f.write(out)


merge_uca()
merge_accels()
if changed:
    # A running Thunar would overwrite the files on exit; let it reload instead.
    subprocess.run(["thunar", "-q"], capture_output=True)
    print("synced: " + "; ".join(changed))
