#!/usr/bin/env bash
# Architecture-specific metapackages (built on each architecture's machine):
#   myshell-hardware   CPU microcode, video decoding and firmware-update pieces that
#                      only exist for some architectures (myshell-desktop depends on it)
#   myshell-nvidia     the NVIDIA driver, set up for niri (installed when one is found;
#                      see myshell-nvidia-setup)
. "$(dirname "$0")/lib.sh"
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
V="$MYSHELL_VERSION+$(date -u +%Y%m%d.%H%M%S)"

case "$ARCH" in
  amd64) HW="intel-microcode, amd64-microcode, intel-media-va-driver, fwupd-amd64-signed" ;;
  arm64) HW="fwupd-arm64-signed" ;;
  *) echo "unsupported architecture: $ARCH" >&2; exit 1 ;;
esac
st=$(mktemp -d)
mkdeb "$st" myshell-hardware "$V" "$ARCH" "myshell: hardware support for $ARCH" "$HW" \
  "CPU microcode, hardware video decoding and signed firmware-update binaries for this" \
  "architecture."
rm -rf "$st"

st=$(mktemp -d); P="$ROOT/packaging/myshell-nvidia"
install -Dm644 "$P/files/modprobe.conf" "$st/etc/modprobe.d/myshell-nvidia.conf"
install -Dm644 "$P/files/niri-profile.json" "$st/etc/nvidia/nvidia-application-profiles-rc.d/50-myshell-niri.json"
MAINT="$P" mkdeb "$st" myshell-nvidia "$V" "$ARCH" "myshell: NVIDIA driver for the myshell desktop" \
  "myshell-desktop, nvidia-driver, nvidia-kernel-dkms, firmware-nvidia-gsp, libnvidia-egl-gbm1,
   nvidia-vulkan-icd, nvidia-suspend-common, nvidia-vaapi-driver, libnvidia-cfg1,
   linux-headers-$ARCH, dkms, gcc, make, mokutil, switcheroo-control" \
  "Debian's NVIDIA driver with what niri needs: kernel modesetting, the GBM backend," \
  "video memory kept across sleep, and the compositor memory profile from niri's docs." \
  "With Secure Boot on, run 'sudo myshell-nvidia-setup' to enroll the signing key."
rm -rf "$st"
