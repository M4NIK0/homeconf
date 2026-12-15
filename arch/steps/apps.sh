#!/usr/bin/env bash
# =============================================================================
#  steps/apps.sh - everyday apps: librewolf, discord, media, OBS, 3D printing
#
#  Usage: ./steps/apps.sh [--confirm]
#  Links the LibreWolf overrides to the repo. Safe to re-run.
# =============================================================================
# shellcheck source=../lib/common.sh
source "$(dirname "$(readlink -f "$0")")/../lib/common.sh"
while [ $# -gt 0 ]; do common_opt "$1" || die "Unknown option: $1 (see --help)"; shift; done

PKGS=(
  librewolf discord
  vlc vlc-plugin-ffmpeg ffmpeg obs-studio
  bambu-studio solidcraft-bin
)

c_step "Apps"
pkgs "${PKGS[@]}"

c_info "Configs"
# LibreWolf moved its profile dir to XDG; link next to whichever one is used.
if [ -d "$CONFIG/librewolf/librewolf" ]; then
  link librewolf/librewolf.overrides.cfg "$CONFIG/librewolf/librewolf/librewolf.overrides.cfg"
else
  link librewolf/librewolf.overrides.cfg "$HOME/.librewolf/librewolf.overrides.cfg"
fi
