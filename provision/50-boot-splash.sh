#!/usr/bin/env bash
# Boot experience: hidden GRUB, quiet kernel, Plymouth splash, flicker-free
# handover to greetd. Hold Esc (UEFI) or Shift (BIOS) at power-on for the
# GRUB menu.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEBIAN_FRONTEND=noninteractive

sudo apt-get install -y -qq --no-install-recommends plymouth plymouth-label >/dev/null

# ---- theme -------------------------------------------------------------------
THEME=/usr/share/plymouth/themes/myshell
sudo install -d "$THEME"
sudo install -m644 config/plymouth/myshell/* "$THEME/"

# Graphics driver + framebuffer in the initramfs so the splash shows early.
echo "FRAMEBUFFER=y" | sudo tee /etc/initramfs-tools/conf.d/splash >/dev/null
for mod in virtio_gpu; do                         # VM GPU; real GPUs come via the plymouth hook
  if lsmod | grep -q "^$mod "; then
    grep -qx "$mod" /etc/initramfs-tools/modules || echo "$mod" | sudo tee -a /etc/initramfs-tools/modules >/dev/null
  fi
done
sudo plymouth-set-default-theme myshell
sudo update-initramfs -u >/dev/null 2>&1

# ---- GRUB: hidden menu, quiet splash -------------------------------------------
PARAMS="quiet splash loglevel=3 vt.global_cursor_default=0 rd.udev.log_level=3 systemd.show_status=false"
sudo sed -i \
  -e 's|^GRUB_TIMEOUT=.*|GRUB_TIMEOUT=0|' \
  -e "s|^GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT=\"$PARAMS\"|" \
  /etc/default/grub
grep -q '^GRUB_TIMEOUT_STYLE=' /etc/default/grub \
  && sudo sed -i 's|^GRUB_TIMEOUT_STYLE=.*|GRUB_TIMEOUT_STYLE=hidden|' /etc/default/grub \
  || echo 'GRUB_TIMEOUT_STYLE=hidden' | sudo tee -a /etc/default/grub >/dev/null
sudo update-grub >/dev/null 2>&1

# ---- greetd takes over from the splash without a console flash -----------------
sudo install -Dm644 config/greetd.service /etc/systemd/system/greetd.service
sudo systemctl daemon-reload
sudo systemctl enable greetd >/dev/null 2>&1

echo "boot-splash: ok (theme: $(sudo plymouth-set-default-theme))"
