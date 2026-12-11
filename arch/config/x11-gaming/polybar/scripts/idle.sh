#!/bin/sh
# idle_inhibitor: activated = screen blanking / DPMS off (the session starts that way)
if [ "${1:-}" = toggle ]; then
  if xset q | grep -q 'DPMS is Enabled'; then xset s off -dpms; else xset s on +dpms; fi
fi
if xset q | grep -q 'DPMS is Enabled'; then
  echo "%{F#a6adc8}󰈉%{F-}"
else
  echo "󰈈"
fi
