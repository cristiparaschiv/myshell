#!/usr/bin/env bash
# Network shares (discover, connect, share) + security defaults
# (firewall, automatic security updates).
set -euo pipefail
cd "$(dirname "$0")/.."
export DEBIAN_FRONTEND=noninteractive

sudo apt-get install -y -qq --no-install-recommends \
  avahi-daemon libnss-mdns gvfs-backends samba wsdd2 acl ufw unattended-upgrades smbclient >/dev/null

# ---- every person may share folders (sambashare) and manage printers (lpadmin) --
for g in sambashare lpadmin; do
  for u in $(awk -F: '$3 >= 1000 && $3 < 60000 && $7 !~ /(nologin|false)$/ {print $1}' /etc/passwd); do
    id -nG "$u" | grep -qw "$g" || sudo usermod -aG "$g" "$u"
  done
  # New accounts too.
  grep -q "^EXTRA_GROUPS=.*$g" /etc/adduser.conf 2>/dev/null || {
    sudo sed -i 's/^#\?ADD_EXTRA_GROUPS=.*/ADD_EXTRA_GROUPS=1/' /etc/adduser.conf
    if grep -q '^#\?EXTRA_GROUPS=' /etc/adduser.conf; then
      sudo sed -i "s/^#\?EXTRA_GROUPS=\"\(.*\)\"/EXTRA_GROUPS=\"\1 $g\"/" /etc/adduser.conf
    else
      echo "EXTRA_GROUPS=\"$g\"" | sudo tee -a /etc/adduser.conf >/dev/null
    fi
  }
done
sudo systemctl enable --now smbd wsdd2 avahi-daemon >/dev/null 2>&1

# ---- firewall: block incoming, allow what this desktop offers on the LAN --------
sudo ufw --force reset >/dev/null
sudo ufw default deny incoming >/dev/null
sudo ufw default allow outgoing >/dev/null
for net in 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 fe80::/10; do
  sudo ufw allow from "$net" to any app Samba comment 'myshell: file sharing (LAN)' >/dev/null
  sudo ufw allow from "$net" to any port 3702 proto udp comment 'myshell: wsdd (LAN)' >/dev/null
  sudo ufw allow from "$net" to any port 5357 proto tcp comment 'myshell: wsdd (LAN)' >/dev/null
done
sudo ufw allow 5353/udp comment 'myshell: mDNS discovery' >/dev/null
# Keep SSH reachable if this machine runs an SSH server (e.g. development VMs).
if systemctl is-enabled ssh >/dev/null 2>&1; then
  sudo ufw allow OpenSSH comment 'myshell: ssh server is enabled' >/dev/null
fi
sudo ufw --force enable >/dev/null

# ---- automatic security updates -------------------------------------------------
printf 'APT::Periodic::Update-Package-Lists "1";\nAPT::Periodic::Unattended-Upgrade "1";\n' \
  | sudo tee /etc/apt/apt.conf.d/20auto-upgrades >/dev/null
sudo systemctl enable --now unattended-upgrades >/dev/null 2>&1

echo "network: ok ($(sudo ufw status | head -1))"
