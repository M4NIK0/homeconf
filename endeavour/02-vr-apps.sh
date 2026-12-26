#!/usr/bin/env bash
# Envision (+ Monado, xrizer), WayVR, Proton-RTSP and ProtonUp-Qt from the AUR.
source "$(dirname "$0")/lib.sh"

nvidia-smi >/dev/null || die "NVIDIA driver is not working. Did you reboot after step 1?"

say "Installing AUR packages (WayVR compiles from source, be patient)"
missing=()
for p in envision-xr-git monado-git xrizer-git wayvr-bin proton-rtsp-bin protonup-qt; do
    if pacman -Q "$p" >/dev/null 2>&1; then echo "already installed: $p"; else missing+=("$p"); fi
done
if [ "${#missing[@]}" -gt 0 ]; then yay -S "${missing[@]}"; fi

hook=/etc/pacman.d/hooks/80-monado-no-realtime.hook
if [ "$MONADO_REALTIME" = 0 ]; then
    say "Removing Monado's realtime capability (and keeping it off after updates)"
    sudo install -Dm644 "$HERE/files/80-monado-no-realtime.hook" "$hook"
    if [ -n "$(getcap /usr/bin/monado-service)" ]; then sudo setcap -r /usr/bin/monado-service; fi
else
    say "Giving Monado its realtime capability"
    sudo rm -f "$hook"
    sudo setcap CAP_SYS_NICE=eip /usr/bin/monado-service
fi

say "Done. Next: ./03-user-config.sh"
