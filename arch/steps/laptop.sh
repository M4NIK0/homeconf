#!/usr/bin/env bash
# =============================================================================
#  steps/laptop.sh - laptop only: optimus-manager, watercooler-manager, display profiles
#
#  - optimus-manager: GPU switching, for the X11 / i3 session only. Every boot
#    starts in hybrid mode (both GPUs on), so Hyprland is never affected. Its
#    Qt tray is started by i3 only.
#  - watercooler-manager (LCT21001/LCT21002 water cooler, Bluetooth LE): tray
#    app started by Hyprland and i3 at login.
#  - External display profiles: steps/laptop-displays.sh (run at the end; can
#    also be run alone on a system already set up).
#
#  Usage: ./steps/laptop.sh [--confirm]
#  Safe to re-run (updates watercooler-manager).
# =============================================================================
# shellcheck source=../lib/common.sh
source "$(dirname "$(readlink -f "$0")")/../lib/common.sh"
while [ $# -gt 0 ]; do common_opt "$1" || die "Unknown option: $1 (see --help)"; shift; done

PKGS=(
  optimus-manager optimus-manager-qt
  bluez bluez-utils
  python python-gobject libayatana-appindicator   # watercooler-manager tray (pystray)
)
# Python tray app, no Linux packaging upstream
WATERCOOLER_REPO="https://github.com/aditzel/watercooler-manager"
WATERCOOLER_DIR="$HOME/.local/share/watercooler-manager"
SYSTEMD_USER_DIR="$CONFIG/systemd/user"
# Started by the Hyprland / i3 configs once the display is up (laptops only)
LAPTOP_TARGET="laptop-tray.target"

# /etc/optimus-manager/optimus-manager.conf only overrides the keys it sets
optimus_manager_config() {
  local conf="/etc/optimus-manager/optimus-manager.conf"
  sudo mkdir -p "$(dirname "$conf")"
  if sudo grep -q '^startup_mode' "$conf" 2>/dev/null; then
    sudo sed -i 's/^startup_mode.*/startup_mode=hybrid/' "$conf"
  elif sudo grep -q '^\[optimus\]' "$conf" 2>/dev/null; then
    sudo sed -i '/^\[optimus\]/a startup_mode=hybrid' "$conf"
  else
    printf '[optimus]\nstartup_mode=hybrid\n' | sudo tee -a "$conf" >/dev/null
  fi
  c_info "optimus-manager: boots in hybrid mode ($conf)"
}

watercooler_install() {
  c_info "Installing watercooler-manager in $WATERCOOLER_DIR"
  if [ -d "$WATERCOOLER_DIR/.git" ]; then
    # Managed checkout: update it, dropping the local patch below
    git -C "$WATERCOOLER_DIR" fetch --depth=1 origin
    git -C "$WATERCOOLER_DIR" reset --hard FETCH_HEAD
  else
    mkdir -p "$(dirname "$WATERCOOLER_DIR")"
    git clone --depth=1 "$WATERCOOLER_REPO" "$WATERCOOLER_DIR"
  fi

  # Upstream imports the Windows-only winshell unconditionally; make it optional
  # (only used on Windows: on Linux, settings go to ~/.watercooler.json).
  sed -i 's/^import winshell$/try:\n    import winshell\nexcept ImportError:\n    winshell = None/' \
    "$WATERCOOLER_DIR/src/watercooler_manager/settings.py"

  # The venv sees the system python-gobject (pystray's appindicator backend)
  [ -x "$WATERCOOLER_DIR/venv/bin/python" ] \
    || python -m venv --system-site-packages "$WATERCOOLER_DIR/venv"
  # requirements.txt also lists Windows-only packages: install the others, unpinned
  # (the pinned versions predate the Python Arch ships and have no wheels for it)
  grep -viE '^(bleak-winrt|winshell|pywin32)\b' "$WATERCOOLER_DIR/requirements.txt" \
    | sed 's/[=<>~!].*//' >"$WATERCOOLER_DIR/requirements-linux.txt"
  "$WATERCOOLER_DIR/venv/bin/pip" install --quiet --upgrade -r "$WATERCOOLER_DIR/requirements-linux.txt"
}

c_step "Laptop: optimus-manager, watercooler-manager, display profiles"
pkgs "${PKGS[@]}"

# GPU switching daemon: system service, started at boot (needed by the i3 tray)
optimus_manager_config
sudo systemctl enable optimus-manager.service
# watercooler-manager talks to the cooler over Bluetooth LE
sudo systemctl enable --now bluetooth.service

watercooler_install

# Tray apps: user services. laptop-tray.target (watercooler-manager) is started
# by Hyprland and i3; optimus-manager-qt is not part of it and is started by
# i3 only, since GPU switching is for the X11 session.
mkdir -p "$SYSTEMD_USER_DIR"
cat >"$SYSTEMD_USER_DIR/$LAPTOP_TARGET" <<'UNIT'
# Installed by homeconf/arch/steps/laptop.sh
# Started by Hyprland / i3 at login, once WAYLAND_DISPLAY / DISPLAY are known.
[Unit]
Description=Laptop tray apps (watercooler-manager)
UNIT
cat >"$SYSTEMD_USER_DIR/optimus-manager-qt.service" <<'UNIT'
# Installed by homeconf/arch/steps/laptop.sh
# Not enabled: started by the i3 (X11 gaming) session only.
[Unit]
Description=Optimus Manager Qt (GPU switching tray, X11 session)

[Service]
ExecStart=/usr/bin/optimus-manager-qt
Restart=on-failure
RestartSec=5
UNIT
cat >"$SYSTEMD_USER_DIR/watercooler-manager.service" <<UNIT
# Installed by homeconf/arch/steps/laptop.sh
[Unit]
Description=Water Cooler Manager (LCT21001/LCT21002 tray)
PartOf=$LAPTOP_TARGET
After=$LAPTOP_TARGET

[Service]
# StatusNotifierItem tray: shows in waybar (polybar gets the XEmbed fallback)
Environment=PYSTRAY_BACKEND=appindicator
WorkingDirectory=$WATERCOOLER_DIR/src
ExecStart=$WATERCOOLER_DIR/venv/bin/python $WATERCOOLER_DIR/src/main.py
Restart=on-failure
RestartSec=5

[Install]
WantedBy=$LAPTOP_TARGET
UNIT
systemctl --user daemon-reload
systemctl --user enable watercooler-manager.service

c_info "GPU switching (optimus-manager-qt tray) is in the i3 / X11 gaming session only;"
c_info "each boot starts in hybrid mode, which is what Hyprland uses."
c_info "Reboot so optimus-manager.service starts; the tray apps start at your next login."

# External display profiles: own script, so it can be run alone
if [ ${#NOCONFIRM[@]} -eq 0 ]; then
  "$STEPS_DIR/laptop-displays.sh" --confirm
else
  "$STEPS_DIR/laptop-displays.sh"
fi
