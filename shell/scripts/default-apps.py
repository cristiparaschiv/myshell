#!/usr/bin/python3 -I
"""Default apps for the Settings page.

  default-apps.py list                  JSON: categories with current default + candidates
  default-apps.py set <category> <desktop-id>
Defaults are written per user (~/.config/mimeapps.list) via xdg-mime, for every
file type in the category, so "Images" covers PNG, JPEG, WebP, …
"""
import configparser
import json
import os
import subprocess
import sys

CATEGORIES = [
    ("web", "Web browser", "public", ["x-scheme-handler/http", "x-scheme-handler/https", "text/html", "application/xhtml+xml"]),
    ("mail", "Email", "mail", ["x-scheme-handler/mailto"]),
    ("files", "Files & folders", "folder", ["inode/directory"]),
    ("text", "Text files", "description", ["text/plain", "text/markdown", "application/x-shellscript", "text/x-python"]),
    ("images", "Images", "image", ["image/jpeg", "image/png", "image/gif", "image/webp", "image/bmp", "image/tiff",
                                   "image/svg+xml", "image/avif", "image/heif"]),
    ("pdf", "PDF documents", "picture_as_pdf", ["application/pdf"]),
    ("music", "Music", "music_note", ["audio/mpeg", "audio/flac", "audio/ogg", "audio/x-vorbis+ogg", "audio/wav",
                                      "audio/x-wav", "audio/mp4", "audio/x-m4a", "audio/aac", "audio/opus"]),
    ("video", "Videos", "movie", ["video/mp4", "video/x-matroska", "video/webm", "video/quicktime", "video/x-msvideo",
                                  "video/mpeg", "video/ogg"]),
    ("archives", "Archives", "folder_zip", ["application/zip", "application/x-tar", "application/gzip",
                                            "application/x-compressed-tar", "application/x-xz-compressed-tar",
                                            "application/x-7z-compressed", "application/vnd.rar", "application/x-rar"]),
]

home = os.path.expanduser("~")
data_home = os.environ.get("XDG_DATA_HOME", os.path.join(home, ".local/share"))
data_dirs = os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
dirs = [data_home, os.path.join(data_home, "flatpak/exports/share"), "/var/lib/flatpak/exports/share"] + data_dirs


def apps():
    """desktop-id -> entry; earlier dirs win (user overrides system)."""
    found = {}
    for d in dirs:
        base = os.path.join(d, "applications")
        for root, _, files in os.walk(base):
            for f in files:
                if not f.endswith(".desktop"):
                    continue
                did = os.path.relpath(os.path.join(root, f), base).replace("/", "-")
                if did in found:
                    continue
                cp = configparser.ConfigParser(interpolation=None, strict=False)
                cp.optionxform = str
                try:
                    cp.read(os.path.join(root, f), encoding="utf-8")
                    e = cp["Desktop Entry"]
                except Exception:
                    continue
                found[did] = {
                    "id": did,
                    "name": e.get("Name", did),
                    "icon": e.get("Icon", ""),
                    "mimes": [m for m in e.get("MimeType", "").split(";") if m],
                    # Hidden apps and terminal-only programs (vim, …) aren't offered.
                    "hidden": e.get("NoDisplay", "false") == "true" or e.get("Hidden", "false") == "true"
                              or e.get("Type", "Application") != "Application" or e.get("Terminal", "false") == "true",
                }
    return found


def query(mime):
    r = subprocess.run(["xdg-mime", "query", "default", mime], capture_output=True, text=True)
    return r.stdout.strip()


cmd = sys.argv[1] if len(sys.argv) > 1 else "list"
if cmd == "list":
    all_apps = apps()
    out = []
    for key, label, icon, mimes in CATEGORIES:
        current = query(mimes[0])
        cands = [a for a in all_apps.values()
                 if any(m in a["mimes"] for m in mimes) and (not a["hidden"] or a["id"] == current)]
        cands.sort(key=lambda a: a["name"].lower())
        out.append({"key": key, "label": label, "icon": icon, "current": current,
                    "apps": [{"id": a["id"], "name": a["name"], "icon": a["icon"]} for a in cands]})
    print(json.dumps(out))
elif cmd == "set" and len(sys.argv) == 4:
    key, did = sys.argv[2], sys.argv[3]
    mimes = next((c[3] for c in CATEGORIES if c[0] == key), None)
    if not mimes or did not in apps():
        print("unknown category or app", file=sys.stderr); sys.exit(1)
    subprocess.run(["xdg-mime", "default", did] + mimes, check=True)
    if key == "web":
        subprocess.run(["xdg-settings", "set", "default-web-browser", did], capture_output=True)
else:
    print(__doc__, file=sys.stderr); sys.exit(1)
