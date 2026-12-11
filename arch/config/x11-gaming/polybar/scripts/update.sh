#!/bin/sh
# custom/update: keep only the "text" field of the waybar script's JSON
"$HOME/.config/waybar/scripts/update" data 2>/dev/null \
  | sed -n 's/.*"text": *"\([^"]*\)".*/\1/p'
