#!/usr/bin/env bash
# save-display-profile.sh <name> - Hyprland's `autorandr --save` (laptops)
#
# Saves the current monitor layout (arranged with wdisplays, for example) as
# the kanshi profile <name>. kanshi re-applies it whenever this same set of
# displays is connected. Saving under an existing name replaces that profile.
#
# The laptop panel (eDP-*) is matched by connector; external displays by
# make / model / serial, so they match whatever port they are plugged into.
set -euo pipefail

name="${1:-}"
[[ "$name" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "usage: $(basename "$0") <profile-name>  (letters, digits, - and _)" >&2; exit 1; }
command -v kanshi >/dev/null || { echo "kanshi is not installed (setup.sh --laptop)" >&2; exit 1; }
[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] || { echo "Run this from a Hyprland session." >&2; exit 1; }

cfg="${XDG_CONFIG_HOME:-$HOME/.config}/kanshi/config"
mkdir -p "$(dirname "$cfg")"
touch "$cfg"

block=$(hyprctl monitors all -j | jq -r --arg name "$name" '
  def known: if . == null or . == "" then "Unknown" else . end;
  def crit:  if (.name | test("^eDP")) then .name
             else "\(.make | known) \(.model | known) \(.serial | known)" end;
  def tf:    ["normal","90","180","270","flipped","flipped-90","flipped-180","flipped-270"][.transform // 0];
  "profile \($name) {",
  (.[] | if .disabled then
           "  output \(crit | tojson) disable"
         else
           "  output \(crit | tojson) enable mode \(.width)x\(.height)@\(.refreshRate * 1000 | round / 1000)Hz position \(.x),\(.y) scale \(.scale) transform \(tf)"
         end),
  "}"')

# Drop the old profile of that name (blocks written by this script), append the new one
tmp=$(mktemp)
awk -v n="$name" '$0 == "profile " n " {" { skip = 1; next } skip && $0 == "}" { skip = 0; next } !skip' "$cfg" >"$tmp"
sed -i -e :a -e '/^\n*$/{$d;N;ba' -e '}' "$tmp"   # trailing blank lines
{ [ -s "$tmp" ] && printf '\n'; printf '%s\n' "$block"; } >>"$tmp"
mv "$tmp" "$cfg"

echo "Saved profile '$name' in $cfg:"
echo "$block"

if pgrep -u "$(id -u)" -x kanshi >/dev/null; then
  kanshictl reload
else
  setsid -f kanshi >/dev/null 2>&1
fi
