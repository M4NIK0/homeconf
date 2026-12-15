#!/usr/bin/env bash
# =============================================================================
#  steps/audio.sh - PipeWire + WirePlumber audio (no audio suspension)
#
#  Usage: ./steps/audio.sh [--confirm]
#  Safe to re-run.
# =============================================================================
# shellcheck source=../lib/common.sh
source "$(dirname "$(readlink -f "$0")")/../lib/common.sh"
while [ $# -gt 0 ]; do common_opt "$1" || die "Unknown option: $1 (see --help)"; shift; done

PKGS=(pipewire pipewire-audio pipewire-alsa pipewire-pulse wireplumber pavucontrol)

c_step "Audio: PipeWire"
pkgs "${PKGS[@]}"

systemctl --user disable --now pulseaudio.socket pulseaudio.service 2>/dev/null || true
systemctl --user enable --now pipewire.socket pipewire-pulse.socket wireplumber.service

c_info "Disabling audio suspension in WirePlumber"
mkdir -p "$CONFIG/wireplumber/wireplumber.conf.d"
cat >"$CONFIG/wireplumber/wireplumber.conf.d/disable-suspend.conf" <<'EOF'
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
systemctl --user restart pipewire pipewire-pulse wireplumber || true
pactl info 2>/dev/null | grep 'Server Name' || true
