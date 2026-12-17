#!/usr/bin/env bash
# Mirrors the hl.monitor() blocks of hyprland.lua (the desktop's fixed layout).
# Laptops (setup.sh --laptop): an autorandr profile saved for the displays now
# connected wins over this layout - arrange them with arandr, then
# `autorandr --save <name>`.
if command -v autorandr >/dev/null && [ -n "$(autorandr --detected 2>/dev/null)" ]; then
  autorandr --change && exit 0
fi

# Connector names differ on X11 (e.g. HDMI-A-1 -> HDMI-1 / HDMI-A-0 / HDMI-0),
# so each monitor is matched by EDID first, then by name guesses.
# Format: "<wayland connector>  <mode>  <refresh>  <position>  <primary 0|1>"
LAYOUT=(
  "DP-2      1920x1200  59.95  0x1080     0"
  "DP-1      1920x1200  59.95  1920x1080  1"
  "HDMI-A-1  1920x1080  60     1920x0     0"
)
set -u

mapfile -t connected < <(xrandr --query | awk '$2=="connected"{print $1}')
declare -A xedid used
while read -r out hex; do [ -n "$out" ] && xedid[$out]=$hex; done < <(
  xrandr --prop | awk '
    /^[^ \t]/        { out=$1; grab=0; next }
    /EDID:/          { grab=1; next }
    grab && NF==1 && $1 ~ /^[0-9a-f]+$/ { e[out]=e[out] $1; next }
                     { grab=0 }
    END { for (o in e) print o, e[o] }')

sys_edid() {
  local f hex
  for f in /sys/class/drm/card*-"$1"/edid; do
    [ -r "$f" ] || continue
    hex=$(od -An -v -tx1 "$f" | tr -d ' \n')
    [ -n "$hex" ] && { echo "$hex"; return; }
  done
}

guess_names() {
  local n=$1 num
  case $n in
    HDMI-A-*) num=${n#HDMI-A-}; echo "HDMI-$num HDMI-A-$((num-1)) HDMI-$((num-1)) HDMI-A-$num" ;;
    DP-*)     num=${n#DP-};     echo "DP-$num DP-$((num-1)) DisplayPort-$((num-1)) DP$((num-1))" ;;
    DVI-D-*)  num=${n#DVI-D-};  echo "DVI-D-$num DVI-D-$((num-1)) DVI-$num DVI-$((num-1))" ;;
    *)        echo "$n" ;;
  esac
}

args=()
for line in "${LAYOUT[@]}"; do
  read -r wl mode rate pos primary <<<"$line"
  target="" cands=()
  edid=$(sys_edid "$wl")
  if [ -n "$edid" ]; then
    for o in "${connected[@]}"; do
      [ "${xedid[$o]:-}" = "$edid" ] && [ -z "${used[$o]:-}" ] && cands+=("$o")
    done
  fi
  if [ ${#cands[@]} -eq 1 ]; then
    target=${cands[0]}
  else
    pool=("${cands[@]}"); [ ${#pool[@]} -eq 0 ] && pool=("${connected[@]}")
    for g in $(guess_names "$wl"); do
      for o in "${pool[@]}"; do
        if [ "$o" = "$g" ] && [ -z "${used[$o]:-}" ]; then target=$o; break 2; fi
      done
    done
    [ -z "$target" ] && [ ${#cands[@]} -gt 1 ] && target=${cands[0]}
  fi
  if [ -z "$target" ]; then echo "monitors.sh: no X output found for $wl" >&2; continue; fi
  used[$target]=1
  args+=(--output "$target" --mode "$mode" --rate "$rate" --pos "$pos")
  [ "$primary" = 1 ] && args+=(--primary)
done

if [ ${#args[@]} -gt 0 ] && xrandr "${args[@]}"; then exit 0; fi
echo "monitors.sh: layout failed, falling back to xrandr --auto" >&2
xrandr --auto
