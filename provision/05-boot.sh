#!/usr/bin/env bash
# Keep the text console invisible: no blinking cursor, no kernel messages.
# Matters for the greeter -> session handoff, where the VT is briefly shown.
set -euo pipefail

PARAMS="quiet loglevel=3 vt.global_cursor_default=0"
if ! grep -q 'vt.global_cursor_default=0' /etc/default/grub; then
  sudo sed -i "s|^GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT=\"$PARAMS\"|" /etc/default/grub
  sudo update-grub >/dev/null 2>&1
fi

# Apply now too, without a reboot.
echo 0 | sudo tee /sys/module/vt/parameters/global_cursor_default >/dev/null 2>&1 || true
sudo dmesg -n 3 || true
echo "boot: ok"
