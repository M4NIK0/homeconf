#!/bin/sh
# Sets the wallpaper of the X11 session (xinitrc, autorandr postswitch).
# Machine-local override written by setup.sh --wallpaper, otherwise the first
# image referenced in hyprpaper.conf.
wp=""
local_wp="${XDG_STATE_HOME:-$HOME/.local/state}/x11-gaming/wallpaper"
[ -r "$local_wp" ] && wp=$(head -n1 "$local_wp")
if [ -z "$wp" ] && [ -r "$HOME/.config/hypr/hyprpaper.conf" ]; then
  wp=$(grep -oE '(~|/)[^,"[:space:]]+\.(png|jpe?g|webp|bmp)' "$HOME/.config/hypr/hyprpaper.conf" | head -n1)
  case $wp in "~"*) wp="$HOME${wp#\~}" ;; esac
fi
[ -n "$wp" ] && [ -f "$wp" ] && exec xwallpaper --zoom "$wp"
exit 0
