# VRChat on Bigscreen Beyond 2e: EndeavourOS, RTX 4070 laptop, KDE Wayland

VRChat (Proton) -> xrizer -> Monado (started by Envision) -> Beyond. WayVR is the desktop overlay.
SteamVR is installed only for its Lighthouse tracking driver. Don't run it while playing.

## Install

Everything in one go: edit `config.env` if you like, then run `./run-all.sh`. It asks for a reboot
twice (after steps 1 and 3). Run `./run-all.sh` again after each and it continues where it stopped.
`--restart` starts over. Or run the steps yourself:

| Step | Does | Then |
|---|---|---|
| `config.env` | Settings: refresh mode, render scale, IPD | edit if you like |
| `./01-system.sh` | Full update, NVIDIA driver with the Beyond DSC fix, tweaks (sudo) | **reboot** |
| `./02-vr-apps.sh` | Envision, Monado, xrizer, WayVR, Proton-RTSP, ProtonUp-Qt (AUR, sudo) | |
| `./03-user-config.sh` | Envision and WayVR settings | **log out / in** |
| `./04-steam.sh` | Guided: SteamVR, room setup, VRChat | |
| `./04b-base-stations.sh` | Base stations wake and sleep with VR (AUR, Bluetooth, sudo) | |
| `./05-check.sh` | Read-only check, headset plugged in | |

## Play

1. Headset plugged into a **DisplayPort wired to the NVIDIA GPU**. Base stations plugged in (they wake by themselves).
2. Controllers and trackers on **before** the next step (Monado has no hotplug).
3. Envision > **Start**. Wait about 20 s. WayVR starts by itself; pick your screens when asked.
4. Start VRChat from Steam.
5. When finished: quit VRChat, then **Stop** in Envision. Never `kill -9` Monado: it can hang the GPU.

**Envision will offer "Set capabilities". Don't click it** while `MONADO_REALTIME=0`.

## Proton versions

- **Proton-RTSP**: use this for VRChat, and only VRChat. It fixes in-world video players and live
  streams. Installed by step 2, updated by `yay`. Select it in VRChat > Properties > Compatibility.
  If it isn't listed, restart Steam.
- **ProtonUp-Qt**: app to install other versions, such as GE-Proton for your other games or as a
  fallback if VRChat misbehaves (must be Proton 9 or newer). Restart Steam after adding one.

## WayVR config

`~/.config/wayvr` is a symlink to `wayvr/` here: edit here, then restart WayVR.

- `wayvr/conf.d/*.yaml`: settings, one or more per file, read in alphabetical order (last wins).
- `wayvr/conf.d/zz-saved-config.json5`: written by WayVR's own settings menu. It is read last, so it
  **overrides your .yaml files**.
- `wayvr/conf.d/zzz-this-machine.yaml`: this machine only, never synced, beats everything above.
  `link-wayvr.sh` creates it: CPU capture with several GPUs, automatic with one.
- `wayvr/openxr_actions.json5`: controller bindings with Monado. Doesn't exist until you copy it from
  `wayvr-examples/`.
- `wayvr-examples/`: commented defaults from WayVR 26.12.0. WayVR does not read this folder.

**Other machines:** sync `wayvr/` and `link-wayvr.sh` side by side, then run `./link-wayvr.sh` there
once. An existing config is backed up, not deleted. Machine-specific files are excluded for Git
(`.gitignore`) and Syncthing (`.stignore`, only if `wayvr/` itself is the shared folder).
Don't move or rename this folder without running `./link-wayvr.sh` again.

## Make it smoother

- VRChat: anti-aliasing off or 2x, pixel lights low, shadows low, limit shown avatars to 10-15,
  block Very Poor avatars.
- GPU at 100% (`nvidia-smi`): lower `RENDER_SCALE` by 10. GPU below 100%: it is the CPU, hide avatars.
- Play on the charger, never on battery.

## 75 or 90 Hz

By default the headset may only offer 90 Hz. Then `DISPLAY_MODE=0` simply gives 90 Hz. To unlock
75 Hz at full resolution, select 75 Hz once in the Beyond Utility **on Windows**. After that both
modes are listed: 0 = 75 Hz, 1 = 90 Hz.

## Eye tracking (optional, after VR works)

Your modified firmware makes the cameras show up as a normal webcam. From Steam install
**Baballonia** (beta branch `expressions`) and **VRCFaceTracking** (beta branch `avalonia`), add the
Babble module in VRCFaceTracking, and enable OSC in VRChat. Start order: Envision, VRCFaceTracking,
Baballonia, VRChat. If eyes don't move, set `"IsEyeSupported": true` in
`~/.config/VRCFaceTracking/CustomLibs/<id>/BabbleConfig.json`.
Guide: https://vronlinux.org/docs/hardware/trackers/baballonia/

## Problems

| Symptom | Fix |
|---|---|
| Rainbow static | DSC patch missing: `./05-check.sh`. A driver update may have outgrown it; newer patch: https://vronlinux.org/docs/hardware/bigscreen-beyond/ |
| SteamVR can't find the display (`CannotDRMLeaseDisplay`, error 498) | It picked the Intel GPU. Quit Steam fully and start it from the app menu (step 4 fixes that entry), not from a terminal |
| Room setup still fails | Skip it: Envision > SteamVR Quick Calibration, headset on the floor, controllers off |
| Headset black | Normal until an app runs. Otherwise replug the link box power |
| Base stations stay asleep or never sleep | `lighthouse-manager-gui` for manual control; log: `~/.local/state/lighthouse-manager/auto.log` |
| Controller missing | Turn it on, then Stop/Start in Envision |
| VRChat opens flat | Launch options missing, or Monado not started first |
| VRChat shows an anti-cheat error | Start it again |

## Undo

    systemctl --user disable --now simply-lighthouse-manager
    sudo rm /etc/pacman.d/hooks/{60-nvidia-bsb,80-monado-no-realtime}.hook
    sudo rm /etc/modules-load.d/ntsync.conf /etc/sysctl.d/90-vr-split-lock.conf
    sudo systemctl disable nvidia-powerd
    sudo pacman -S nvidia-open        # answer y to replace nvidia-open-dkms
    sudo reinstall-kernels && reboot

The laptop screen runs on the Intel GPU, so you should still get a desktop if the NVIDIA module fails.
