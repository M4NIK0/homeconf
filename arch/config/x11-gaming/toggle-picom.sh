#!/bin/sh
# Toggle the compositor (kill it for the lowest input latency in games)
if pgrep -x picom >/dev/null; then
  pkill -x picom; dunstify -t 1500 "Compositor off"
else
  setsid -f picom --config "$HOME/.config/x11-gaming/picom.conf"; dunstify -t 1500 "Compositor on"
fi
