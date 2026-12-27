#!/usr/bin/env bash
# =============================================================================
#  steps/core.sh - core system: multilib, yay, linux-zen + kernel headers, NVIDIA, Vulkan, network, hosts, ssh, keyring
#
#  Usage: ./steps/core.sh [--no-nvidia] [--confirm]
#    --no-nvidia   do not install the NVIDIA driver
#    --confirm     let pacman/yay ask before installing
#
#  The bootloader (GRUB) is never touched. Safe to re-run.
# =============================================================================
# shellcheck source=../lib/common.sh
source "$(dirname "$(readlink -f "$0")")/../lib/common.sh"

DO_NVIDIA=1
while [ $# -gt 0 ]; do
  case "$1" in
    --no-nvidia) DO_NVIDIA=0 ;;
    *) common_opt "$1" || die "Unknown option: $1 (see --help)" ;;
  esac
  shift
done

PKGS=(
  base-devel git openssh xdg-user-dirs   # openssh: ssh client + sshd server
  linux-zen linux-zen-headers
  networkmanager wpa_supplicant network-manager-applet nm-connection-editor openvpn networkmanager-openvpn
  gnome-keyring libsecret seahorse
  zsh btop bleachbit gparted
  vulkan-icd-loader lib32-vulkan-icd-loader vulkan-tools   # Vulkan loader (64/32-bit) + vulkaninfo
)
PKGS_NVIDIA=(nvidia-open-dkms nvidia-utils lib32-nvidia-utils nvidia-settings)

c_step "Core: multilib, yay, kernel, drivers, Vulkan, network, hosts, ssh, keyring"

if ! grep -q '^\[multilib\]' /etc/pacman.conf; then
  c_info "Enabling the multilib repository"
  sudo sed -i '/^#\[multilib\]$/,/^#Include/ s/^#//' /etc/pacman.conf
fi
sudo pacman -Syu "${NOCONFIRM[@]}"
pac "${PKGS[@]}"

# Headers for every installed kernel, so DKMS (nvidia-open-dkms) builds the
# module for each one, not only linux-zen: without them the booted kernel has
# no NVIDIA driver.
mapfile -t KERNELS < <(pacman -Qq linux linux-lts linux-zen linux-hardened 2>/dev/null)
pac "${KERNELS[@]/%/-headers}"

if ! command -v yay >/dev/null; then
  c_info "Bootstrapping yay"
  tmp="$(mktemp -d)"
  git clone --depth=1 https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
  (cd "$tmp/yay-bin" && makepkg -si "${NOCONFIRM[@]}")
  rm -rf "$tmp"
fi

if [ "$DO_NVIDIA" -eq 1 ]; then
  # Keep whatever NVIDIA kernel module is already installed (they conflict).
  if pacman -Qq nvidia nvidia-dkms nvidia-open nvidia-open-dkms 2>/dev/null | grep -q .; then
    pkgs "${PKGS_NVIDIA[@]:1}"
  else
    pkgs "${PKGS_NVIDIA[@]}"
  fi
fi

# Mesa Vulkan drivers for the Intel / AMD GPUs present (the NVIDIA one ships with
# nvidia-utils). Detected from sysfs: PCI display controllers (class 0x03xxxx).
PKGS_VULKAN=()
for dev in /sys/bus/pci/devices/*; do
  [[ "$(cat "$dev/class" 2>/dev/null)" == 0x03* ]] || continue
  case "$(cat "$dev/vendor" 2>/dev/null)" in
    0x8086) PKGS_VULKAN+=(vulkan-intel lib32-vulkan-intel) ;;
    0x1002) PKGS_VULKAN+=(vulkan-radeon lib32-vulkan-radeon) ;;
  esac
done
if [ ${#PKGS_VULKAN[@]} -gt 0 ]; then
  mapfile -t PKGS_VULKAN < <(printf '%s\n' "${PKGS_VULKAN[@]}" | sort -u)
  pac "${PKGS_VULKAN[@]}"
fi

# Use wpa_supplicant as the Wi-Fi backend: with iwd, NetworkManager cannot set up
# 802.1X (WPA-Enterprise) networks such as eduroam from the applet.
nm_restart=0
for f in /etc/NetworkManager/conf.d/*.conf; do
  [ -f "$f" ] || continue
  if grep -q '^[[:space:]]*wifi\.backend[[:space:]]*=[[:space:]]*iwd' "$f"; then
    c_info "Switching NetworkManager Wi-Fi backend to wpa_supplicant in $f"
    sudo sed -i 's/^[[:space:]]*wifi\.backend[[:space:]]*=.*/wifi.backend=wpa_supplicant/' "$f"
    nm_restart=1
  fi
done
if systemctl is-enabled --quiet iwd.service 2>/dev/null || systemctl is-active --quiet iwd.service; then
  c_info "Disabling iwd (NetworkManager starts wpa_supplicant itself)"
  sudo systemctl disable --now iwd.service
  nm_restart=1
fi

sudo systemctl enable --now NetworkManager.service
[ "$nm_restart" -eq 1 ] && sudo systemctl restart NetworkManager.service

# Static hosts: the whole file is rewritten, add new entries here
c_info "Writing /etc/hosts"
sudo_write /etc/hosts 644 <<'EOF'
# Static table lookup for hostnames.
# See hosts(5) for details.
127.0.0.1        localhost
::1              localhost

# GTAV
0.0.0.0 paradise-s1.battleye.com
0.0.0.0 test-s1.battleye.com
0.0.0.0 paradiseenhanced-s1.battleye.com

# materials
172.17.0.1 mat.internal
172.17.0.1 mats.maniko-dev.fr
EOF

# SSH server (sshd ships with openssh)
sudo systemctl enable --now sshd.service

mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
touch "$HOME/.ssh/config" && chmod 600 "$HOME/.ssh/config"
grep -q '^AddKeysToAgent' "$HOME/.ssh/config" || echo "AddKeysToAgent yes" >>"$HOME/.ssh/config"
systemctl --user enable --now ssh-agent.socket || c_warn "Could not enable ssh-agent.socket"

# Secret Service (libsecret) provider, used by apps to store credentials
systemctl --user enable --now gnome-keyring-daemon.socket || c_warn "Could not enable gnome-keyring-daemon.socket"

xdg-user-dirs-update || true
c_info "The bootloader is not updated: if linux-zen is new, add it to your boot menu yourself"
c_info "(GRUB: sudo grub-mkconfig -o /boot/grub/grub.cfg)."
