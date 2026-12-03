#!/usr/bin/env bash
# Install myshell-desktop from the repo onto a fresh minimal Debian 13 root
# (debootstrap) and check the result. Nothing touches the host system except
# the scratch directory. Run on the build VM:  tools/pkg/test-clean-install.sh
set -euo pipefail
REPO="${REPO:-/srv/myshell/repo}"
R="${ROOT_DIR:-/var/tmp/myshell-clean}"
MIRROR="${MIRROR:-http://deb.debian.org/debian}"
command -v debootstrap >/dev/null || sudo apt-get install -y -qq debootstrap >/dev/null

# Unmount only what's below $R. The mounts are made "slave" right after
# mounting, so unmounting them can never propagate back to the host's /dev,
# /sys (cgroups!) or /dev/pts -- a shared rbind would.
cleanup() {
  [ -d "$R" ] || return 0
  findmnt -rn -o TARGET | { grep "^$R/" || true; } | sort -r | while read -r m; do
    sudo umount "$m" 2>/dev/null || sudo umount -l "$m" 2>/dev/null || true
  done
}
trap cleanup EXIT
cleanup; sudo rm -rf "$R"
echo "== debootstrap (minimal trixie)"
sudo debootstrap --variant=minbase --include=ca-certificates trixie "$R" "$MIRROR" >/dev/null
sudo mount -t proc proc "$R/proc"
sudo mount --rbind /sys "$R/sys"; sudo mount --make-rslave "$R/sys"
sudo mount --rbind /dev "$R/dev"; sudo mount --make-rslave "$R/dev"
sudo mkdir -p "$R/srv/myshell"; sudo mount --bind /srv/myshell "$R/srv/myshell"; sudo mount --make-slave "$R/srv/myshell"
# Refuse to continue if the host lost anything (guards this script itself).
host_ok() { for m in /dev/pts /dev/shm /sys/fs/cgroup; do findmnt -n --mountpoint "$m" >/dev/null || return 1; done; }
# Like an installer: no services start inside the target.
printf '#!/bin/sh\nexit 101\n' | sudo tee "$R/usr/sbin/policy-rc.d" >/dev/null; sudo chmod +x "$R/usr/sbin/policy-rc.d"
chr() { sudo chroot "$R" env DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 "$@"; }

echo "== installer-style setup: a person's account, then our repo"
chr useradd -m -s /bin/bash -u 1000 alice
sudo install -Dm644 "$(dirname "$0")/../../config/myshell-archive-keyring.gpg" "$R/usr/share/keyrings/myshell-archive-keyring.gpg"
printf 'Types: deb\nURIs: file:/srv/myshell/repo\nSuites: ./\nSigned-By: /usr/share/keyrings/myshell-archive-keyring.gpg\n' \
  | sudo tee "$R/etc/apt/sources.list.d/myshell.sources" >/dev/null
chr apt-get update -qq

echo "== apt install myshell-desktop"
start=$(date +%s)
chr apt-get install -y -q --no-install-recommends myshell-desktop > /tmp/clean-install.log 2>&1 || {
  echo "INSTALL FAILED:"; grep -E "^E:|error|unmet|Depends:" /tmp/clean-install.log | head -20; exit 1; }
echo "   ok in $(( $(date +%s) - start ))s, $(chr dpkg -l | grep -c '^ii') packages, $(sudo du -sh "$R" | cut -f1)"

echo "== checks"
fail=0
check() { if eval "$2"; then echo "   ok   $1"; else echo "   FAIL $1"; fail=1; fi; }
check "all packages configured"           "! chr dpkg -l | grep -qvE '^(ii|Desired|\\||\\+)'"
check "greetd: alice autologin (locked)"  "grep -q 'user = \"alice\"' $R/etc/greetd/myshell.toml && grep -q MYSHELL_UNLOCKED=0 $R/etc/greetd/myshell.toml && grep -q 'greetd --config /etc/greetd/myshell.toml' $R/etc/systemd/system/greetd.service"
check "greetd enabled, graphical target"  "[ -L $R/etc/systemd/system/display-manager.service ] && readlink $R/etc/systemd/system/default.target | grep -q graphical"
check "diversions in place"               "[ \$(chr dpkg-divert --list | grep -c myshell-desktop) = 4 ]"
check "foot.ini is ours (symlink)"        "[ -L $R/etc/xdg/foot/foot.ini ] && chr grep -q myshell /etc/xdg/foot/foot.ini && [ -f $R/etc/xdg/foot/foot.ini.distrib ]"
check "Nautilus launcher hidden"          "[ ! -e $R/usr/share/applications/org.gnome.Nautilus.desktop ]"
check "niri config valid"                 "chr niri validate -c /etc/niri/config.kdl >/dev/null 2>&1"
check "plymouth theme = myshell"          "chr plymouth-set-default-theme | grep -qx myshell"
check "dconf db compiled"                 "[ -f $R/etc/dconf/db/local ]"
check "alice in sambashare + lpadmin"     "chr id -nG alice | grep -qw sambashare && chr id -nG alice | grep -qw lpadmin"
check "new accounts get both groups"      "grep -q '^EXTRA_GROUPS=.*sambashare.*lpadmin' $R/etc/adduser.conf"
check "firewall enabled on boot"          "grep -q '^ENABLED=yes' $R/etc/ufw/ufw.conf && sudo grep -q 'dport 5353' $R/etc/ufw/user.rules && sudo grep -qE 'dports? [0-9,]*445' $R/etc/ufw/user.rules"
check "greetd's own config untouched"     "grep -q agreety $R/etc/greetd/config.toml"
check "no half-installed conffiles"       "! sudo find $R/etc -name '*.dpkg-new' | grep -q ."
check "zram via zram-generator"           "[ -f $R/etc/systemd/zram-generator.conf ] && ! chr dpkg -l zram-tools 2>/dev/null | grep -q '^ii'"
check "flatpak first-boot unit enabled"   "[ -L $R/etc/systemd/system/multi-user.target.wants/myshell-flatpak-setup.service ]"
check "bash prompt hooked"                "grep -q myshell/bash-prompt.sh $R/etc/bash.bashrc"
check "shell + icons installed"           "[ -f $R/usr/share/myshell/shell.qml ] && [ -d $R/usr/share/icons/WhiteSur-purple-dark ]"
check "shell shaders compiled"            "ls $R/usr/share/myshell/shaders/*.qsb >/dev/null 2>&1"
check "updates: repo + auto-upgrade"      "[ -f $R/etc/apt/sources.list.d/myshell.sources ] && grep -q origin=myshell $R/etc/apt/apt.conf.d/52myshell-auto-upgrades"
check "no Recommends-pulled GNOME session" "! chr dpkg -l gnome-shell gdm3 2>/dev/null | grep -q '^ii'"

echo "== remove (diversions restored)"
chr apt-get remove -y -q myshell-desktop >/dev/null 2>&1
check "no myshell diversions left"       "! chr dpkg-divert --list | grep -q myshell-desktop"
check "greetd config back to greetd's"    "grep -q 'agreety' $R/etc/greetd/config.toml"
check "foot config back to foot's"        "chr dpkg -s foot >/dev/null && [ -f $R/etc/xdg/foot/foot.ini ] && ! grep -q 'myshell' $R/etc/xdg/foot/foot.ini"
check "Nautilus launcher back"            "[ -e $R/usr/share/applications/org.gnome.Nautilus.desktop ]"
cleanup
host_ok || { echo "HOST MOUNTS DAMAGED -- reboot required"; exit 2; }
[ $fail = 0 ] && echo "CLEAN INSTALL TEST PASSED" || { echo "CLEAN INSTALL TEST FAILED (log: /tmp/clean-install.log, root: $R)"; trap - EXIT; cleanup; exit 1; }
