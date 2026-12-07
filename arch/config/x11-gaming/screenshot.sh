#!/bin/sh
# screenshot.sh [region|full]  - saves to ~/Pictures/Screenshots and copies to clipboard
dir="$HOME/Pictures/Screenshots"; mkdir -p "$dir"
file="$dir/$(date +%Y%m%d_%H%M%S).png"
if [ "${1:-full}" = region ]; then maim -s -u "$file" || exit 1; else maim -u "$file" || exit 1; fi
xclip -selection clipboard -t image/png -i "$file"
