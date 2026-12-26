#!/usr/bin/env bash
# Makes ~/.config/wayvr a symlink to the wayvr/ folder next to this script.
# Run once per machine. Safe to re-run. No root.
set -euo pipefail
src=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/wayvr
dst=${XDG_CONFIG_HOME:-$HOME/.config}/wayvr

if pgrep -x wayvr >/dev/null; then echo "Close WayVR first." >&2; exit 1; fi
mkdir -p "$src/conf.d" "$(dirname "$dst")"

# Settings for this machine only: never synced, read last so they beat everything else
local_conf=$src/conf.d/zzz-this-machine.yaml
if [ ! -e "$local_conf" ]; then
    gpus=$(grep -l '^0x03' /sys/bus/pci/devices/*/class | wc -l)
    # Several GPUs: capture through the CPU, sharing frames between GPUs is unreliable
    if [ "${gpus:-1}" -gt 1 ]; then method=PipeWireCpu; else method=Auto; fi
    printf '# This machine only (not synced). Read last, overrides all other files.\ncapture_method: %s\n' "$method" > "$local_conf"
    echo "Created $local_conf ($gpus GPU(s): $method)"
fi

if [ -L "$dst" ] && [ "$(readlink -f "$dst")" = "$(readlink -f "$src")" ]; then
    echo "Already linked: $dst -> $src"; exit 0
elif [ -L "$dst" ]; then
    echo "Replacing old link to $(readlink "$dst")"; rm "$dst"
elif [ -e "$dst" ]; then
    bak=$dst.bak-$(date +%Y%m%d-%H%M%S)
    mv "$dst" "$bak"
    echo "This machine's previous config was kept in $bak"
fi
ln -s "$src" "$dst"
echo "Linked: $dst -> $src"
