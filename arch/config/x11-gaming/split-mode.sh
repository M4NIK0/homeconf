#!/bin/sh
# split-mode.sh h|v  - new windows always split this way (h = side by side, v = stacked)
# autotiling splits vertically when height > width / ratio, so an extreme ratio
# locks it to one direction whatever the window shapes are.
case "$1" in
  h) ratio=0.0001; label=horizontal ;;
  v) ratio=10000;  label=vertical ;;
  *) echo "usage: split-mode.sh h|v" >&2; exit 1 ;;
esac

pkill -x autotiling
setsid -f autotiling --splitratio "$ratio" >/dev/null 2>&1

# autotiling only reacts to the next event: set the focused window now, unless its
# container already splits this way (splitting again would nest it for nothing)
layout=$(i3-msg -t get_tree | jq -r 'first(.. | objects | select(any(.nodes[]?; .focused)) | .layout)')
case "$layout" in
  "split$1"|tabbed|stacked) ;;
  *) i3-msg -q "split $1" ;;
esac

dunstify -t 1500 -h string:x-dunst-stack-tag:split "Split: $label"
