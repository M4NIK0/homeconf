#!/usr/bin/env bash
# One bar per monitor, like waybar. The tray goes on the primary monitor (DP-1).
cfg="$HOME/.config/x11-gaming/polybar/config.ini"
log="$HOME/.local/share/x11-gaming-polybar.log"

pkill -x polybar
for _ in $(seq 50); do pgrep -x polybar >/dev/null || break; sleep 0.1; done

: >"$log"
primary=$(polybar --list-monitors | awk -F: '/\(primary\)/ {print $1; exit}')
polybar --list-monitors | cut -d: -f1 | while read -r m; do
  bar=secondary
  [ "$m" = "$primary" ] && bar=primary
  MONITOR=$m setsid -f polybar --config="$cfg" "$bar" >>"$log" 2>&1
done
