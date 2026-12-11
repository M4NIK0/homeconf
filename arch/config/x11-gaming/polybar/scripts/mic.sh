#!/usr/bin/env bash
# pulseaudio#input module: follows the default source live
print() {
  local vol mute
  vol=$(pactl get-source-volume @DEFAULT_SOURCE@ 2>/dev/null | grep -oE '[0-9]+%' | head -n1)
  mute=$(pactl get-source-mute @DEFAULT_SOURCE@ 2>/dev/null | awk '{print $2}')
  [ -z "$vol" ] && { echo; return; }
  vol=${vol%\%}
  if [ "$mute" = yes ]; then
    printf '%%{F#a6adc8}󰍭 %2s%%%%{F-}\n' "$vol"
  else
    printf '󰍬 %2s%%\n' "$vol"
  fi
}
print
pactl subscribe 2>/dev/null | grep --line-buffered -E "'change' on (source|server)" |
  while read -r _; do print; done
