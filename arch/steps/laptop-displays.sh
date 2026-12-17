#!/usr/bin/env bash
# =============================================================================
#  steps/laptop-displays.sh - laptop external display profiles (part of laptop)
#
#  The desktop's fixed monitor layout cannot fit a laptop, so layouts are
#  arranged by hand and saved as profiles, re-applied whenever the same
#  displays are connected (at login and on hotplug):
#    X11 / i3   arandr to arrange, `autorandr --save <name>` to keep it
#    Hyprland   wdisplays to arrange, `~/.config/hypr/save-display-profile.sh
#               <name>` to keep it (a kanshi profile)
#
#  Run by steps/laptop.sh. Run it alone to add display profiles to a system
#  already set up (after pulling the repo):
#    ./steps/laptop-displays.sh [--confirm]
#  Safe to re-run.
# =============================================================================
# shellcheck source=../lib/common.sh
source "$(dirname "$(readlink -f "$0")")/../lib/common.sh"
while [ $# -gt 0 ]; do common_opt "$1" || die "Unknown option: $1 (see --help)"; shift; done

PKGS=(
  arandr autorandr        # X11
  wdisplays kanshi jq     # Hyprland
)

# check_linked <dir under arch/config> <dest>: the session configs must be the
# repo's (symlinks), or the changes in hyprland.lua / monitors.sh are not live.
check_linked() {
  local src="$CONFIG_SRC/$1" dest="$2"
  if [ ! -e "$dest" ]; then
    c_info "skip    $dest does not exist (session not installed)"
  elif [ -L "$dest" ] && [ "$(readlink -f "$dest")" = "$(readlink -f "$src")" ]; then
    c_info "ok      $dest -> repo"
  else
    c_warn "$dest is not a link to the repo: re-run its step (hyprland / x11) to pick up the display changes."
  fi
}

c_step "Laptop: external display profiles (arandr/autorandr, wdisplays/kanshi)"
pkgs "${PKGS[@]}"

# X11: monitors.sh (xinitrc) loads the autorandr profile of the connected
# displays; autorandr's udev rule reloads one on hotplug, and its service after
# suspend. The postswitch hook redraws polybar and the wallpaper.
link autorandr/postswitch "$CONFIG/autorandr/postswitch"
if systemctl cat autorandr.service >/dev/null 2>&1; then
  sudo systemctl enable autorandr.service
fi
# Hyprland: hyprland.lua starts kanshi once a profile is saved.

check_linked hypr "$CONFIG/hypr"
check_linked x11-gaming "$CONFIG/x11-gaming"

c_info "Arrange external displays with arandr (X11) or wdisplays (Hyprland), then save the layout:"
c_info "  X11:      autorandr --save <name>"
c_info "  Hyprland: ~/.config/hypr/save-display-profile.sh <name>"
c_info "Sessions already open pick this up at their next login."
