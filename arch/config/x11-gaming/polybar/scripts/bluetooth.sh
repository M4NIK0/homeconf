#!/bin/sh
# bluetooth module: off / on / connected icons from waybar's bluetooth.jsonc
show=$(timeout 2 bluetoothctl show 2>/dev/null)
if [ -z "$show" ]; then echo "󰂲"; exit 0; fi           # disabled / no adapter
if ! printf '%s\n' "$show" | grep -qE 'Powered: yes|PowerState: on'; then
  echo "󰂲"                                              # off
elif [ -n "$(timeout 2 bluetoothctl devices Connected 2>/dev/null)" ]; then
  echo "󰂱"                                              # connected
else
  echo "󰂰"                                              # on
fi
