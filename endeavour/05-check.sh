#!/usr/bin/env bash
# Read-only health check. Run it any time, ideally with the headset plugged in.
source "$(dirname "$0")/lib.sh"
ok()  { printf '  \e[32mOK\e[0m   %s\n' "$*"; }
bad() { printf '  \e[31mBAD\e[0m  %s\n' "$*"; }
t()   { local good=$1 no=$2; shift 2; if "$@" >/dev/null 2>&1; then ok "$good"; else bad "$no"; fi; }

say "System"
t "kernel matches installed modules" "kernel was updated: reboot" test -d "/usr/lib/modules/$(uname -r)"
t "NVIDIA driver works" "nvidia-smi fails: reboot / re-run step 1" nvidia-smi
t "DSC patch is in the driver source" "DSC patch missing: expect rainbow static" \
    bash -c 'grep -q "VESA DSC 1.1" /usr/src/nvidia-*/src/common/modeset/timing/nvt_dsc_pps.c'
t "running the locally built module" "not using the DKMS module" \
    bash -c 'modinfo -n nvidia-modeset | grep -q /updates/'
t "ntsync available" "no /dev/ntsync (slower Proton)" test -c /dev/ntsync
if [ "$MONADO_REALTIME" = 0 ]; then
    t "Monado realtime capability is off" "Monado has realtime capability: re-run step 2" \
        bash -c '[ -z "$(getcap /usr/bin/monado-service)" ]'
fi

say "Apps"
for p in steam envision-xr-git monado-git xrizer-git wayvr proton-rtsp-bin protonup-qt; do
    t "$p" "$p not installed" pacman -Q "$p"
done
S=$HOME/.steam/root
t "SteamVR installed" "SteamVR missing from the main Steam library" test -d "$S/steamapps/common/SteamVR"
t "room setup done" "no room setup: run it once in SteamVR" test -s "$S/config/chaperone_info.vrchap"
t "Steam sees OpenXR variable" "variable not set: log out and back in" \
    test "${PRESSURE_VESSEL_IMPORT_OPENXR_1_RUNTIMES:-}" = 1

if pgrep -x steam >/dev/null; then
    t "Steam runs with the NVIDIA GPU first" "Steam started without the GPU fix: quit it, start it from the menu" steam_on_nvidia
fi

say "Base stations"
t "simply-lighthouse-manager" "not installed: run ./04b-base-stations.sh" pacman -Q simply-lighthouse-manager
t "Bluetooth on" "Bluetooth is off" systemctl is-active bluetooth
t "power service running" "service not running: run ./04b-base-stations.sh" systemctl --user is-active simply-lighthouse-manager

say "Headset"
t "Beyond on USB" "no Bigscreen USB device (35bd)" grep -qx 35bd /sys/bus/usb/devices/*/idVendor
found=0
for c in /sys/class/drm/card*-*; do
    # EDID vendor bytes 09 27 = "BIG" (Bigscreen)
    [ "$(od -An -tx1 -j8 -N2 "$c/edid" 2>/dev/null | tr -d ' ')" = 0927 ] || continue
    found=1
    drv=$(basename "$(readlink -f "$c/device/device/driver")")
    if [ "$drv" = nvidia ]; then ok "display on ${c##*/} (NVIDIA)"
    else bad "display on ${c##*/} ($drv): use a port wired to the NVIDIA GPU"; fi
done
[ "$found" = 1 ] || bad "Beyond display not detected (link box powered? DisplayPort plugged?)"
