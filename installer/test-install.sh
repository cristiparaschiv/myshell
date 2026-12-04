#!/usr/bin/env bash
# End-to-end installer test: install the ISO into a fresh QEMU/KVM machine with no
# person at the keyboard, boot the result, and check it from the inside.
#   test-install.sh <iso>          (amd64; needs qemu-system-x86, KVM, python3)
# The ISO's own preseed is used as-is; a test preseed served over HTTP answers what a
# person normally would (language, account, disk) and adds a reporting service that
# prints the checks to the serial console on first boot and powers off.
set -euo pipefail
ISO=$(realpath "${1:?usage: test-install.sh <iso>}")
ROOT=$(cd "$(dirname "$0")/.." && pwd)
W=$(mktemp -d); trap 'kill $(jobs -p) 2>/dev/null || true; rm -rf "$W"' EXIT
KVM=(-enable-kvm -cpu host -smp 4 -m 4096)

# The main preseed's late_command, plus: the reporting service.
main_late=$(awk '/^d-i preseed\/late_command/ {on=1} on {print} on && !/\\$/ {exit}' "$ROOT/installer/preseed.cfg" \
  | sed 's/^d-i preseed\/late_command string //; s/\\$//' | tr -d '\n' | tr -s ' ')
cat > "$W/report.sh" <<'EOF'
#!/bin/sh
# First-boot checks, printed to the serial console.
sleep 20
r() { if sh -c "$2" >/dev/null 2>&1; then echo "CHECK ok   $1"; else echo "CHECK FAIL $1"; fi; }
{
  echo "=== myshell install report"
  r "myshell-desktop installed"   "dpkg -s myshell-desktop | grep -q 'Status: install ok installed'"
  r "no broken packages"          "! dpkg -l | grep -qE '^(iU|iF|iH)'"
  r "greetd running"              "systemctl is-active greetd"
  r "greetd config for the user"  "grep -q tester /etc/greetd/myshell.toml"
  r "graphical target"            "[ \$(systemctl get-default) = graphical.target ]"
  r "firewall active"             "ufw status | grep -q 'Status: active'"
  r "zram swap"                   "swapon --show | grep -q zram"
  r "boot splash theme"           "grep -q myshell /etc/plymouth/plymouthd.conf"
  r "repo verifies with release key" "apt-get update 2>&1 | grep -q cristiparaschiv.github.io && ! apt-get update 2>&1 | grep -qE '^(W|E):'"
  r "automatic updates include us"  "grep -q origin=myshell /etc/apt/apt.conf.d/52myshell-auto-upgrades"
  r "user can sudo"               "id -nG tester | grep -qw sudo"
  r "Wi-Fi, Bluetooth audio, video" "dpkg -s wpasupplicant libspa-0.2-bluetooth libavcodec61 mesa-va-drivers | grep -q 'Status: install ok installed'"
  r "hardware support + microcode"  "dpkg -s myshell-hardware intel-microcode | grep -q 'Status: install ok installed'"
  r "USB drives (NTFS, exFAT)"      "command -v ntfs-3g && command -v mkfs.exfat"
  r "NVIDIA package installable"    "apt-get install -s -q myshell-nvidia"
  r "no NVIDIA here, none installed" "! dpkg -s myshell-nvidia"
  r "snapshots: apt hook + setup"   "[ -f /etc/apt/apt.conf.d/80myshell-snapshot ] && systemctl is-enabled myshell-snapshot-setup"
  r "hibernate: off in a VM"        "/usr/libexec/myshell/myshell-hibernate status | grep -q 'virtual machine' && [ ! -e /etc/systemd/logind.conf.d/50-myshell-hibernate.conf ]"
  r "no failed units"             "[ -z \"\$(systemctl --failed --no-legend --plain | grep -v ci-report)\" ]"
  systemctl --failed --no-legend --plain | sed 's/^/  failed: /'
  echo "=== end of report"
} > /dev/ttyS0 2>&1
systemctl poweroff
EOF
cat > "$W/test.cfg" <<EOF
d-i debian-installer/locale string en_US.UTF-8
d-i keyboard-configuration/xkb-keymap select us
d-i netcfg/choose_interface select auto
d-i netcfg/get_hostname string myshell-test
d-i netcfg/get_domain string
d-i time/zone string UTC
d-i clock-setup/utc boolean true
d-i passwd/user-fullname string Test Person
d-i passwd/username string tester
d-i passwd/user-password password test-password
d-i passwd/user-password-again password test-password
d-i partman-auto/disk string /dev/vda
d-i partman-auto/method string regular
d-i partman-auto/choose_recipe select atomic
d-i partman-partitioning/confirm_write_new_label boolean true
d-i partman/choose_partition select finish
d-i partman/confirm boolean true
d-i partman/confirm_nooverwrite boolean true
d-i grub-installer/bootdev string /dev/vda
d-i debian-installer/exit/poweroff boolean true
d-i preseed/late_command string $main_late; \
  wget -q -O /target/usr/local/sbin/ci-report http://10.0.2.2:8765/report.sh; chmod 755 /target/usr/local/sbin/ci-report; \
  printf '[Unit]\nAfter=graphical.target\n[Service]\nType=oneshot\nExecStart=/usr/local/sbin/ci-report\n[Install]\nWantedBy=graphical.target\n' > /target/etc/systemd/system/ci-report.service; \
  in-target systemctl enable ci-report.service; \
  in-target sed -i 's/^GRUB_CMDLINE_LINUX=.*/GRUB_CMDLINE_LINUX="console=ttyS0,115200 console=tty0"/' /etc/default/grub; \
  in-target update-grub
EOF
(cd "$W" && python3 -m http.server 8765 --bind 127.0.0.1 >/dev/null 2>&1) &

# Kernel + initrd straight from the ISO, so the test can pass its own boot parameters.
xorriso -osirrox on -indev "$ISO" -extract /install.amd/vmlinuz "$W/vmlinuz" -extract /install.amd/initrd.gz "$W/initrd.gz" >/dev/null 2>&1
qemu-img create -q -f qcow2 "$W/disk.qcow2" 30G

echo "== install (unattended; log: install.log)"
start=$(date +%s)
timeout 3600 qemu-system-x86_64 "${KVM[@]}" -nographic -no-reboot \
  -drive file="$W/disk.qcow2",if=virtio -cdrom "$ISO" -nic user,model=virtio-net-pci \
  -kernel "$W/vmlinuz" -initrd "$W/initrd.gz" \
  -append "auto=true priority=critical locale=en_US.UTF-8 keymap=us hostname=myshell-test domain= preseed/file=/cdrom/preseed.cfg url=http://10.0.2.2:8765/test.cfg console=ttyS0,115200 DEBIAN_FRONTEND=text ---" \
  > install.log 2>&1 &
qemu=$!
# Unattended means no questions: the installer stopping at one is a failure, now.
while kill -0 "$qemu" 2>/dev/null; do
  if grep -qaE "Press enter to continue|Prompt: '\?' for help" install.log; then
    kill "$qemu"; echo "the installer stopped at a question:"
    sed -E 's/\x1b\[[0-9;?]*[a-zA-Z]//g' install.log | tr -s ' ' | grep -av 'installer' | tail -25; exit 1
  fi
  sleep 10
done
wait "$qemu" || { echo "install did not finish"; tail -40 install.log; exit 1; }
echo "   done in $(( ($(date +%s) - start) / 60 )) min"

echo "== first boot (log: boot.log)"
timeout 900 qemu-system-x86_64 "${KVM[@]}" -nographic -no-reboot \
  -drive file="$W/disk.qcow2",if=virtio -nic user,model=virtio-net-pci -vga virtio \
  > boot.log 2>&1 || { echo "first boot did not power off"; tail -60 boot.log; exit 1; }
sed -n '/=== myshell install report/,/=== end of report/p' boot.log | tr -d '\r'
grep -q '=== end of report' boot.log || { echo "no report"; tail -60 boot.log; exit 1; }
! grep -q 'CHECK FAIL' boot.log || { echo "INSTALL TEST FAILED"; exit 1; }
echo "INSTALL TEST PASSED"
