#!/usr/bin/env bash
# =============================================================================
#  steps/hyprland.sh - Hyprland desktop: waybar, swaync, rofi, kitty, dolphin + its configs
#
#  Usage: ./steps/hyprland.sh [--confirm]
#  Links ~/.config/{hypr,waybar,rofi} and the Hyprland portal config to the repo.
#  Safe to re-run.
# =============================================================================
# shellcheck source=../lib/common.sh
source "$(dirname "$(readlink -f "$0")")/../lib/common.sh"
while [ $# -gt 0 ]; do common_opt "$1" || die "Unknown option: $1 (see --help)"; shift; done

PKGS=(
  hyprland hyprpaper uwsm xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
  waybar swaync rofi kitty dolphin
  grim slurp wl-clipboard playerctl brightnessctl
  gwenview kimageformats qt5-imageformats imlib2 dconf-editor
  hyprmod
  hyprpolkitagent xorg-xhost
)

c_step "Hyprland: desktop"
pkgs "${PKGS[@]}"
mkdir -p "$HOME/Pictures/Screenshots"

c_info "Configs"
link hypr "$CONFIG/hypr"
link waybar "$CONFIG/waybar"
link rofi "$CONFIG/rofi"
link xdg-desktop-portal/hyprland-portals.conf "$CONFIG/xdg-desktop-portal/hyprland-portals.conf"
