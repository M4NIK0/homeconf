#!/usr/bin/env bash
set -euo pipefail

echo "==> Installing PipeWire audio stack..."

sudo pacman -S --needed \
    pipewire \
    pipewire-audio \
    pipewire-pulse \
    wireplumber

echo "==> Disabling standalone PulseAudio..."

systemctl --user disable --now pulseaudio.socket pulseaudio.service 2>/dev/null || true

echo "==> Enabling PipeWire services..."

systemctl --user enable --now pipewire.socket
systemctl --user enable --now pipewire-pulse.socket
systemctl --user enable --now wireplumber.service

echo "==> Configuring WirePlumber to disable audio suspension..."

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/wireplumber/wireplumber.conf.d"
CONFIG_FILE="$CONFIG_DIR/disable-suspend.conf"

mkdir -p "$CONFIG_DIR"

cat > "$CONFIG_FILE" <<'EOF'
monitor.alsa.rules = [
  {
    matches = [
      {
        node.name = "~alsa_.*"
      }
    ]
    actions = {
      update-props = {
        session.suspend-timeout-seconds = 0
      }
    }
  }
]
EOF

echo "==> Restarting audio services..."

systemctl --user restart pipewire wireplumber pipewire-pulse

echo
echo "==> Audio setup complete!"
echo
pactl info | grep 'Server Name' || true
