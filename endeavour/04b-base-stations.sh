#!/usr/bin/env bash
# Base stations on with VR, asleep after it. Works with Monado and SteamVR (Bluetooth LE).
# simply-lighthouse-manager is the maintained fork of openvr-lighthouse-manager-linux,
# which only reacts to SteamVR and would ignore Monado/Envision.
source "$(dirname "$0")/lib.sh"

if pacman -Q openvr-lighthouse-manager-linux >/dev/null 2>&1; then
    say "Removing openvr-lighthouse-manager-linux (replaced by the fork)"
    if pgrep -x vrserver >/dev/null; then die "Quit SteamVR first."; fi
    sudo pacman -Rns openvr-lighthouse-manager-linux
fi
# Its installer leaves these links behind, and they block the new package
for l in /usr/bin/lighthouse-manager /usr/bin/lighthouse-manager-gui; do
    if [ -L "$l" ] && [[ $(readlink "$l") == */SteamVR/drivers/lighthouse-manager/* ]]; then sudo rm -v "$l"; fi
done

say "Installing simply-lighthouse-manager with its GUI (AUR)"
if ! pacman -Q simply-lighthouse-manager >/dev/null 2>&1; then yay -S simply-lighthouse-manager; fi

say "Bluetooth on (now and at boot)"
sudo systemctl enable --now bluetooth.service
bluetoothctl --timeout 5 power on >/dev/null || warn "Could not power on Bluetooth."

say "Choosing your base stations (plug them in; sleeping is fine)"
# Stations SteamVR has already seen, e.g. LHB-BC40290E
s=$HOME/.steam/root/config/steamvr.vrsettings
ids=()
if [ -s "$s" ]; then
    mapfile -t ids < <(jq -r '.driver_lighthouse.PowerManagedBaseStations2 // ""' "$s" | grep -oE 'LHB-[0-9A-F]{8}' | sort -u)
fi
if [ "${#ids[@]}" -eq 0 ]; then
    lighthouse-manager --list || true
    read -rp "    IDs to manage, separated by spaces (only your own!): " -a ids
fi
failed=0
for id in "${ids[@]}"; do lighthouse-manager --manage "$id" || failed=1; done
if [ "$failed" = 1 ] || [ "${#ids[@]}" -eq 0 ]; then
    die "Not all base stations were set up. Check their power and distance, then run this again."
fi

say "Starting the background service"
systemctl --user enable --now simply-lighthouse-manager.service

say "Done. Opening the GUI (later: 'lighthouse-manager-gui' or the app menu)"
(setsid lighthouse-manager-gui >/dev/null 2>&1 &)
