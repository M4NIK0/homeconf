#!/usr/bin/env bash
# System part: patched NVIDIA module + small tweaks. Uses sudo. REBOOT afterwards.
source "$(dirname "$0")/lib.sh"

say "Installing the DSC patch and the pacman hook that re-applies it on driver updates"
sudo install -Dm644 "$HERE/files/nvidia-bsb-dsc-fix.patch" /usr/local/share/nvidia-bsb/dsc-fix.patch
sudo install -Dm755 "$HERE/files/nvidia-bsb-patch.sh"      /usr/local/bin/nvidia-bsb-patch
sudo install -Dm644 "$HERE/files/60-nvidia-bsb.hook"       /etc/pacman.d/hooks/60-nvidia-bsb.hook

say "Full update + switch nvidia-open -> nvidia-open-dkms (same driver, built locally)"
warn "pacman will ask to remove nvidia-open: answer y. The build takes a minute or two."
sudo pacman -Syu --needed dkms linux-headers patch steam jq nvidia-open-dkms

say "Verifying the patched module"
kver=$(pacman -Ql linux | awk -F/ '/\/vmlinuz$/ {print $5}')
grep -q 'VESA DSC 1.1' /usr/src/nvidia-*/src/common/modeset/timing/nvt_dsc_pps.c \
    || die "Driver source is not patched. Do not continue; see README 'Undo'."
mod=$(modinfo -k "$kver" -n nvidia-modeset) || die "No NVIDIA module for $kver. See README 'Undo'."
[[ $mod == */updates/* ]] || die "Unexpected module location: $mod"
echo "OK: $mod"

say "Tweaks: ntsync, split-lock mitigation off, NVIDIA Dynamic Boost"
echo ntsync | sudo tee /etc/modules-load.d/ntsync.conf
echo 'kernel.split_lock_mitigate = 0' | sudo tee /etc/sysctl.d/90-vr-split-lock.conf
sudo systemctl enable nvidia-powerd.service

say "Done. REBOOT now, then run ./02-vr-apps.sh"
