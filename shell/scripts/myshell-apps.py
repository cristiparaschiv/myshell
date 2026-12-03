#!/usr/bin/python3 -I
"""Backend for the Apps store: Flathub (per-user Flatpak) and Debian (PackageKit).

Every command prints JSON, one object per line, so the UI can stream progress:
  {"event": "progress", "percent": 42, "status": "Downloading"}
  {"event": "done"}                       or  {"event": "error", "message": "..."}

Commands:
  state <catalog.json>          installed/available/icon for each catalog app
  installed                     all installed Flatpak apps (user + system)
  install <flathub|debian> <id>
  remove  <flathub|debian> <id>
  updates                       {"flatpak": n, "system": n}
  update                        update all Flatpak apps, then Debian packages
  refresh                       refresh Flathub metadata (icons) and package lists
  hardware                      detected hardware + recommended drivers/firmware
  install-packages <pkg>...     install Debian packages (enables non-free first if needed)
  bundle-state <catalog.json>   installed/available state of each bundle
  install-bundle <catalog.json> <bundle-id>
"""
import json
import os
import subprocess
import sys

import gi

gi.require_version("Flatpak", "1.0")
gi.require_version("PackageKitGlib", "1.0")
from gi.repository import Flatpak, GLib, PackageKitGlib  # noqa: E402

REMOTE = "flathub"
TRUSTED = PackageKitGlib.transaction_flag_bitfield_from_string("only-trusted")
ARCH = Flatpak.get_default_arch()


def emit(**obj):
    print(json.dumps(obj), flush=True)


_user = None


def user_inst():
    """Per-user installation; adds the Flathub remote on first use (no password)."""
    global _user
    if _user is None:
        _user = Flatpak.Installation.new_user(None)
        try:
            _user.get_remote_by_name(REMOTE, None)
        except GLib.Error:
            subprocess.run(["flatpak", "remote-add", "--user", "--if-not-exists", REMOTE,
                            "https://dl.flathub.org/repo/flathub.flatpakrepo"], capture_output=True)
            _user = Flatpak.Installation.new_user(None)
    return _user


def system_inst():
    return Flatpak.Installation.new_system(None)


def installed_flatpak_ids():
    ids = {}
    for inst, where in ((user_inst(), "user"), (system_inst(), "system")):
        for ref in inst.list_installed_refs_by_kind(Flatpak.RefKind.APP, None):
            ids[ref.get_name()] = where
    return ids


def appstream_icon(app_id):
    for base in (os.path.expanduser("~/.local/share/flatpak"), "/var/lib/flatpak"):
        for size in ("128x128", "64x64"):
            p = f"{base}/appstream/{REMOTE}/{ARCH}/active/icons/{size}/{app_id}.png"
            if os.path.exists(p):
                return p
    return ""


def available_flatpak_ids():
    try:
        refs = user_inst().list_remote_refs_sync(REMOTE, None)
    except GLib.Error:
        return None  # offline: unknown
    return {r.get_name() for r in refs if r.get_kind() == Flatpak.RefKind.APP and r.get_arch() == ARCH}


def deb_status(packages):
    """{pkg: (installed, available)} via dpkg / apt-cache."""
    out = {}
    q = subprocess.run(["dpkg-query", "-W", "-f=${Package} ${db:Status-Status}\n", *packages],
                       capture_output=True, text=True)
    installed = {l.split()[0] for l in q.stdout.splitlines() if l.endswith(" installed")}
    pol = subprocess.run(["apt-cache", "policy", *packages], capture_output=True, text=True).stdout
    available, cur = set(), None
    for line in pol.splitlines():
        if line and not line.startswith(" "):
            cur = line.rstrip(":")
        elif "Candidate:" in line and "(none)" not in line and cur:
            available.add(cur)
    for p in packages:
        out[p] = (p in installed, p in available)
    return out


# ---- commands ------------------------------------------------------------

def cmd_state(catalog_path):
    with open(catalog_path) as f:
        catalog = json.load(f)
    flat_installed = installed_flatpak_ids()
    flat_available = available_flatpak_ids()
    debs = deb_status([a["id"] for a in catalog["apps"] if a["source"] == "debian"])
    state = {}
    for a in catalog["apps"]:
        if a["source"] == "flathub":
            state[a["id"]] = {
                "installed": a["id"] in flat_installed,
                "available": True if flat_available is None else a["id"] in flat_available,
                "icon": appstream_icon(a["id"]),
                "scope": flat_installed.get(a["id"], ""),
            }
        else:
            inst, avail = debs.get(a["id"], (False, False))
            state[a["id"]] = {"installed": inst, "available": avail, "icon": "", "scope": "system"}
    emit(event="state", apps=state, online=flat_available is not None)


def cmd_installed():
    apps = []
    for inst, where in ((user_inst(), "user"), (system_inst(), "system")):
        for ref in inst.list_installed_refs_by_kind(Flatpak.RefKind.APP, None):
            apps.append({"id": ref.get_name(), "name": ref.get_appdata_name() or ref.get_name(),
                         "summary": ref.get_appdata_summary() or "", "scope": where,
                         "size": ref.get_installed_size(), "icon": appstream_icon(ref.get_name())})
    emit(event="installed", apps=sorted(apps, key=lambda a: a["name"].lower()))


def run_flatpak_transaction(setup, inst):
    t = Flatpak.Transaction.new_for_installation(inst, None)
    t.add_default_dependency_sources()
    setup(t)
    ops = {"n": 0, "total": 1}

    def on_ready(tr):
        ops["total"] = max(1, len(tr.get_operations()))
        return True

    def on_new_op(tr, op, progress):
        ops["n"] += 1
        name = Flatpak.Ref.parse(op.get_ref()).get_name()
        progress.set_update_frequency(250)

        def changed(p):
            # Overall percent across all operations (runtimes + app).
            overall = ((ops["n"] - 1) + p.get_progress() / 100) / ops["total"] * 100
            emit(event="progress", percent=round(overall), status=p.get_status() or "Working", ref=name)

        progress.connect("changed", changed)

    def on_error(tr, op, err, details):
        emit(event="error", message=err.message)
        return False  # abort

    t.connect("ready", on_ready)
    t.connect("new-operation", on_new_op)
    t.connect("operation-error", on_error)
    t.run(None)


def pk_progress(progress, ptype, _data=None):
    if ptype == PackageKitGlib.ProgressType.PERCENTAGE:
        pct = progress.get_property("percentage")
        if 0 <= pct <= 100:
            emit(event="progress", percent=pct, status="Installing")
    elif ptype == PackageKitGlib.ProgressType.STATUS:
        emit(event="status", status=PackageKitGlib.status_enum_to_string(progress.get_property("status")))


def pk_resolve(client, name, installed):
    flt = PackageKitGlib.filter_bitfield_from_string("installed" if installed else "~installed")
    res = client.resolve(flt, [name], None, lambda *a: None, None)
    pkgs = res.get_package_array()
    if not pkgs:
        raise RuntimeError(f"package {name} not found")
    return [pkgs[0].get_id()]


def cmd_install(source, ident):
    if source == "flathub":
        run_flatpak_transaction(lambda t: t.add_install(REMOTE, f"app/{ident}/{ARCH}/stable", None), user_inst())
    else:
        client = PackageKitGlib.Client()
        ids = pk_resolve(client, ident, installed=False)
        client.install_packages(TRUSTED, ids, None, pk_progress, None)
    emit(event="done")


def cmd_remove(source, ident):
    if source == "flathub":
        where = installed_flatpak_ids().get(ident, "user")
        inst = user_inst() if where == "user" else system_inst()
        run_flatpak_transaction(lambda t: t.add_uninstall(f"app/{ident}/{ARCH}/stable"), inst)
    else:
        client = PackageKitGlib.Client()
        ids = pk_resolve(client, ident, installed=True)
        client.remove_packages(0, ids, False, True, None, pk_progress, None)
    emit(event="done")


def flatpak_updates(inst):
    try:
        return [r.format_ref() for r in inst.list_installed_refs_for_update(None)]
    except GLib.Error:
        return []


def firmware_updates():
    """Devices with a firmware update available (fwupd; metadata refreshed by fwupd-refresh.timer)."""
    try:
        r = subprocess.run(["fwupdmgr", "get-updates", "--json"], capture_output=True, text=True, timeout=60)
        return len(json.loads(r.stdout or "{}").get("Devices", []))
    except (FileNotFoundError, subprocess.TimeoutExpired, ValueError):
        return 0


def cmd_updates():
    flat = len(flatpak_updates(user_inst())) + len(flatpak_updates(system_inst()))
    try:
        client = PackageKitGlib.Client()
        res = client.get_updates(0, None, lambda *a: None, None)
        system = len(res.get_package_array())
    except GLib.Error:
        system = 0
    emit(event="updates", flatpak=flat, system=system, firmware=firmware_updates())


def cmd_update():
    for inst in (user_inst(), system_inst()):
        refs = flatpak_updates(inst)
        if refs:
            run_flatpak_transaction(lambda t, refs=refs: [t.add_update(r, None, None) for r in refs], inst)
    client = PackageKitGlib.Client()
    pkgs = client.get_updates(0, None, lambda *a: None, None).get_package_array()
    if pkgs:
        client.update_packages(TRUSTED, [p.get_id() for p in pkgs], None, pk_progress, None)
    if firmware_updates():
        emit(event="status", status="Updating firmware")
        r = subprocess.run(["fwupdmgr", "update", "--assume-yes", "--no-reboot-check"], capture_output=True, text=True)
        if r.returncode == 0:
            emit(event="warning", message="Restart to finish the firmware update.")
    emit(event="done")


def cmd_refresh():
    try:
        user_inst().update_appstream_sync(REMOTE, None, None, None)
    except GLib.Error as e:
        emit(event="warning", message=e.message)
    try:
        PackageKitGlib.Client().refresh_cache(False, None, lambda *a: None, None)
    except GLib.Error as e:
        emit(event="warning", message=e.message)
    emit(event="done")


# ---- non-free sources -------------------------------------------------------

SYSCONFIG = "/usr/libexec/myshell/myshell-sysconfig"
NONFREE_HINTS = ("nvidia", "firmware-", "-microcode", "mscorefonts", "steam-devices", "-non-free")


def nonfree_enabled():
    text = ""
    for path in ["/etc/apt/sources.list"] + [f"/etc/apt/sources.list.d/{f}" for f in os.listdir("/etc/apt/sources.list.d")]:
        try:
            with open(path) as f:
                text += f.read()
        except OSError:
            pass
    import re
    active = "\n".join(l for l in text.splitlines() if not l.lstrip().startswith("#"))
    return (re.search(r"(?<![\w-])contrib(?![\w-])", active) is not None
            and re.search(r"(?<![\w-])non-free(?![\w-])", active) is not None
            and "non-free-firmware" in active)


def ensure_nonfree():
    """Enable contrib/non-free/non-free-firmware via pkexec (polkit dialog)."""
    if nonfree_enabled():
        return
    emit(event="status", status="Enabling additional software sources")
    r = subprocess.run(["pkexec", SYSCONFIG, "enable-nonfree"], capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError("Additional software sources were not enabled" +
                           (" (cancelled)" if r.returncode in (126, 127) else ""))
    PackageKitGlib.Client().refresh_cache(False, None, lambda *a: None, None)


def pk_install_names(names):
    """Install Debian packages by name in one PackageKit transaction."""
    if any(h in n for n in names for h in NONFREE_HINTS):
        ensure_nonfree()
    if any("mscorefonts" in n for n in names):
        subprocess.run(["pkexec", SYSCONFIG, "accept-msfonts-eula"], check=True)
    client = PackageKitGlib.Client()
    flt = PackageKitGlib.filter_bitfield_from_string("~installed")
    res = client.resolve(flt, names, None, lambda *a: None, None)
    ids = [p.get_id() for p in res.get_package_array()]
    if not ids:
        return 0
    client.install_packages(TRUSTED, ids, None, pk_progress, None)
    return len(ids)


def cmd_install_packages(*names):
    pk_install_names(list(names))
    emit(event="done")


# ---- hardware detection ---------------------------------------------------------

def lspci():
    """[(class, vendor_id, vendor, device)] from `lspci -nnmm`."""
    try:
        out = subprocess.run(["lspci", "-nnmm"], capture_output=True, text=True).stdout
    except FileNotFoundError:
        return []
    import shlex
    devs = []
    for line in out.splitlines():
        f = shlex.split(line)
        if len(f) < 4:
            continue
        cls, vendor, device = f[1], f[2], f[3]
        vid = vendor[vendor.rfind("[") + 1:vendor.rfind("]")] if "[" in vendor else ""
        strip = lambda x: x[:x.rfind(" [")] if " [" in x else x
        devs.append((strip(cls), vid.lower(), strip(vendor), strip(device)))
    return devs


def installed(pkgs):
    return all(deb_status([p]).get(p, (False, False))[0] for p in pkgs)


def cmd_hardware():
    items = []
    arch = subprocess.run(["dpkg", "--print-architecture"], capture_output=True, text=True).stdout.strip()

    def add(kind, title, detail, pkgs, note="", nonfree=True):
        pkgs = [p for p in pkgs if p]
        items.append({"kind": kind, "title": title, "detail": detail, "packages": pkgs,
                      "installed": installed(pkgs) if pkgs else True, "nonfree": nonfree, "note": note})

    for cls, vid, vendor, device in lspci():
        gpu = any(k in cls for k in ("VGA", "3D controller", "Display controller"))
        net = "Network controller" in cls
        if gpu and vid == "10de":
            add("gpu", "NVIDIA graphics", device, ["nvidia-driver", "firmware-misc-nonfree", f"linux-headers-{arch}"],
                "NVIDIA's driver: better performance, Vulkan and CUDA. Needs a restart. With Secure Boot on, "
                "you'll be asked to enrol a key on the next boot.")
        elif gpu and vid == "1002":
            add("gpu", "AMD graphics", device, ["firmware-amd-graphics", "mesa-vulkan-drivers", "mesa-va-drivers"],
                "Firmware and Vulkan/video acceleration for AMD graphics.")
        elif gpu and vid == "8086":
            add("gpu", "Intel graphics", device,
                ["firmware-intel-graphics", "mesa-vulkan-drivers"] + (["intel-media-va-driver-non-free"] if arch == "amd64" else []),
                "Firmware, Vulkan and hardware video decoding for Intel graphics.")
        elif gpu:
            add("gpu", vendor + " graphics", device, [], "No extra driver needed.", nonfree=False)
        elif net:
            fw = {"8086": "firmware-iwlwifi", "10ec": "firmware-realtek", "14e4": "firmware-brcm80211",
                  "168c": "firmware-atheros", "17cb": "firmware-atheros", "14c3": "firmware-mediatek"}.get(vid)
            if fw:
                add("wifi", vendor + " Wi-Fi", device, [fw], "Wireless firmware.")

    cpu = open("/proc/cpuinfo").read()
    if "GenuineIntel" in cpu:
        add("cpu", "Intel processor", "Security and stability fixes", ["intel-microcode"], "CPU microcode updates.")
    elif "AuthenticAMD" in cpu:
        add("cpu", "AMD processor", "Security and stability fixes", ["amd64-microcode"], "CPU microcode updates.")

    # Firmware the kernel asked for but couldn't find.
    log = subprocess.run(["journalctl", "-k", "-b", "--no-pager", "-q"], capture_output=True, text=True).stdout
    missing = sorted({l.split("firmware")[-1].strip(": ") for l in log.splitlines()
                      if "failed to load" in l and "firmware" in l})
    if missing:
        add("firmware", "Missing firmware", ", ".join(missing)[:120], ["firmware-linux-nonfree"],
            "Some devices asked for firmware that isn't installed.")

    # isenkram: packages Debian associates with this hardware (printers, devices…).
    try:
        found = subprocess.run(["isenkram-lookup"], capture_output=True, text=True, timeout=30).stdout.split()
        found = [p for p in found if not deb_status([p]).get(p, (False, False))[0]]
        if found:
            add("device", "Device support", "Suggested by Debian for your hardware", found[:8],
                "Extra packages Debian recommends for devices it found.", nonfree=False)
    except (FileNotFoundError, subprocess.TimeoutExpired):
        pass

    emit(event="hardware", items=items, nonfree=nonfree_enabled(), arch=arch)


# ---- bundles ------------------------------------------------------------------------

def bundle_steps(bundle, arch):
    debs = [p for p in bundle.get("debian", []) if not (isinstance(p, dict) and arch not in p.get("arch", [arch]))]
    debs = [p["id"] if isinstance(p, dict) else p for p in debs]
    return debs, bundle.get("flathub", [])


def cmd_bundle_state(catalog_path):
    with open(catalog_path) as f:
        catalog = json.load(f)
    arch = subprocess.run(["dpkg", "--print-architecture"], capture_output=True, text=True).stdout.strip()
    flat_installed = installed_flatpak_ids()
    flat_available = available_flatpak_ids()
    state = {}
    for b in catalog.get("bundles", []):
        debs, flats = bundle_steps(b, arch)
        st = deb_status(debs) if debs else {}
        missing_debs = [p for p in debs if not st.get(p, (False, False))[0]]
        missing_flats = [a for a in flats if a not in flat_installed]
        unavailable = [a for a in missing_flats if flat_available is not None and a not in flat_available]
        state[b["id"]] = {"installed": not missing_debs and not [a for a in missing_flats if a not in unavailable],
                          "unavailable": unavailable, "missing": missing_debs + missing_flats}
    emit(event="bundles", bundles=state, nonfree=nonfree_enabled())


def cmd_install_bundle(catalog_path, bundle_id):
    with open(catalog_path) as f:
        catalog = json.load(f)
    b = next(x for x in catalog["bundles"] if x["id"] == bundle_id)
    arch = subprocess.run(["dpkg", "--print-architecture"], capture_output=True, text=True).stdout.strip()
    debs, flats = bundle_steps(b, arch)
    if debs:
        pk_install_names(debs)
    available = available_flatpak_ids()
    flats = [a for a in flats if a not in installed_flatpak_ids() and (available is None or a in available)]
    if flats:
        run_flatpak_transaction(lambda t: [t.add_install(REMOTE, f"app/{a}/{ARCH}/stable", None) for a in flats], user_inst())
    emit(event="done")


def main(argv):
    cmds = {"state": cmd_state, "installed": cmd_installed, "install": cmd_install, "remove": cmd_remove,
            "updates": cmd_updates, "update": cmd_update, "refresh": cmd_refresh,
            "hardware": cmd_hardware, "install-packages": cmd_install_packages,
            "bundle-state": cmd_bundle_state, "install-bundle": cmd_install_bundle}
    if len(argv) < 2 or argv[1] not in cmds:
        print(__doc__, file=sys.stderr)
        return 2
    try:
        cmds[argv[1]](*argv[2:])
    except (GLib.Error, RuntimeError) as e:
        emit(event="error", message=getattr(e, "message", None) or str(e))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
