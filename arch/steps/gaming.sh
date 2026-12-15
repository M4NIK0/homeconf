#!/usr/bin/env bash
# =============================================================================
#  steps/gaming.sh - gaming apps: steam, proton, prism, gamemode, mangohud, controllers
#
#  Usage: ./steps/gaming.sh [--confirm]
#  Needs multilib (core step). The X11 / i3 session is the separate x11 step.
#  Safe to re-run.
# =============================================================================
# shellcheck source=../lib/common.sh
source "$(dirname "$(readlink -f "$0")")/../lib/common.sh"
while [ $# -gt 0 ]; do common_opt "$1" || die "Unknown option: $1 (see --help)"; shift; done

PKGS=(
  steam protonup-qt prismlauncher
  gamemode lib32-gamemode mangohud lib32-mangohud
  joystick evtest
)

c_step "Gaming: apps"
grep -q '^\[multilib\]' /etc/pacman.conf || die "multilib is not enabled (run the core step first)."
pkgs "${PKGS[@]}"
sudo usermod -aG gamemode "$USER_NAME" 2>/dev/null || true
