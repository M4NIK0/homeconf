#!/usr/bin/env bash
# Guided Steam part: SteamVR (tracking driver only), VRChat, video codec. No root.
source "$(dirname "$0")/lib.sh"
pause() { read -rp "    $1 Press Enter when done. "; }

say "Steam on the NVIDIA GPU"
# SteamVR otherwise picks the Intel GPU and fails with CannotDRMLeaseDisplay. It has to be
# set on Steam itself: SteamVR launch options do not reach its compositor.
# https://github.com/ValveSoftware/SteamVR-for-Linux/issues/1073
gpu=$(nvidia_id) || die "NVIDIA GPU not found."
apps=${XDG_DATA_HOME:-$HOME/.local/share}/applications
mkdir -p "$apps"
sed "s|^Exec=|Exec=env MESA_VK_DEVICE_SELECT=$gpu |" /usr/share/applications/steam.desktop > "$apps/steam.desktop"
echo "    OK: the Steam menu entry now starts Steam with $gpu first."

while pgrep -x steam >/dev/null && ! steam_on_nvidia; do
    pause "Quit SteamVR, then Steam (menu Steam > Exit), and wait until it is fully closed."
done
if ! pgrep -x steam >/dev/null; then
    (MESA_VK_DEVICE_SELECT=$gpu setsid steam >/dev/null 2>&1 &)
fi
pause "Log in and let Steam finish updating."

say "SteamVR: Monado borrows its Lighthouse tracking driver"
xdg-open steam://install/250820
pause "Install SteamVR."
echo "    Now plug in the Beyond, power the base stations and controllers, then start"
echo "    SteamVR once and do Room Setup (sets your floor). Bad picture is fine here."
pause "Then QUIT SteamVR completely."

if pgrep -x vrserver >/dev/null; then die "SteamVR is still running. Quit it and re-run this script."; fi
s=$HOME/.steam/root/config/steamvr.vrsettings
if [ -s "$s" ]; then
    cp "$s" "$s.bak-$(date +%s)"
    jq '.power.autoLaunchSteamVROnButtonPress = false' "$s" > "$s.new"
    mv "$s.new" "$s"
    echo "    OK: controllers will no longer auto-start SteamVR."
else
    warn "$s not found: SteamVR never ran. Start it once, then re-run this script."
fi

say "VRChat"
xdg-open steam://install/438100
pause "Install VRChat."
xdg-open steam://unlockh264    # in-world video players need H264
cat <<'T'

    Right-click VRChat > Properties:
      Compatibility > Force a specific tool > the Proton-RTSP entry
      General > Launch options, paste this single line:

PRESSURE_VESSEL_IMPORT_OPENXR_1_RUNTIMES=1 PRESSURE_VESSEL_FILESYSTEMS_RW=$XDG_RUNTIME_DIR/monado_comp_ipc %command%

T
say "Done. Next: ./04b-base-stations.sh"
