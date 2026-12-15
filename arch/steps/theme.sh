#!/usr/bin/env bash
# =============================================================================
#  steps/theme.sh - dark theme everywhere: GTK 3/4, Qt5/6, Kvantum, KDE apps, Papirus
#
#  Usage: ./steps/theme.sh [--confirm]
#  Links the GTK, qt6ct, Kvantum and environment.d configs to the repo.
#  Safe to re-run.
# =============================================================================
# shellcheck source=../lib/common.sh
source "$(dirname "$(readlink -f "$0")")/../lib/common.sh"
while [ $# -gt 0 ]; do common_opt "$1" || die "Unknown option: $1 (see --help)"; shift; done

PKGS=(
  gnome-themes-extra breeze breeze-gtk papirus-icon-theme
  qt6ct kvantum kconfig lxappearance
  papirus-folders
)

c_step "Theme: dark everywhere"
pkgs "${PKGS[@]}"

c_info "Configs"
link gtk-3.0/settings.ini "$CONFIG/gtk-3.0/settings.ini"
link gtk-4.0/settings.ini "$CONFIG/gtk-4.0/settings.ini"
link qt6ct/qt6ct.conf "$CONFIG/qt6ct/qt6ct.conf"
link qt6ct/style-colors.conf "$CONFIG/qt6ct/style-colors.conf"
link Kvantum/kvantum.kvconfig "$CONFIG/Kvantum/kvantum.kvconfig"
link environment.d/90-dark-theme.conf "$CONFIG/environment.d/90-dark-theme.conf"
systemctl --user daemon-reload 2>/dev/null || true   # environment.d

# GTK + xdg-desktop-portal "color-scheme" (what Firefox, Electron, libadwaita follow)
if command -v gsettings >/dev/null; then
  gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
  gsettings set org.gnome.desktop.interface gtk-theme 'Adwaita-dark'
  gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark'
  gsettings set org.gnome.desktop.interface cursor-theme 'breeze_cursors'
fi

# KDE apps (Dolphin, Gwenview...) read kdeglobals. Set keys instead of linking
# the file, since KDE apps write their own state into it.
if command -v kwriteconfig6 >/dev/null; then
  kwriteconfig6 --file kdeglobals --group General   --key ColorScheme BreezeDark
  kwriteconfig6 --file kdeglobals --group UiSettings --key ColorScheme BreezeDark
  kwriteconfig6 --file kdeglobals --group Icons     --key Theme Papirus-Dark
  kwriteconfig6 --file kdeglobals --group "KFileDialog Settings" --key "Show Inline Previews" false
  kwriteconfig6 --file kdeglobals --group "KFileDialog Settings" --key "Show Preview" false
  kwriteconfig6 --file dolphinrc  --group UiSettings --key ColorScheme BreezeDark
else
  c_warn "kwriteconfig6 not found, KDE apps not configured."
fi

if command -v papirus-folders >/dev/null; then
  papirus-folders -C magenta --theme Papirus-Dark
fi

# Hyprland: make sure Qt apps use qt6ct even when not started through uwsm
hypr="$CONFIG_SRC/hypr/hyprland.lua"
if [ -f "$hypr" ] && ! grep -q 'QT_QPA_PLATFORMTHEME' "$hypr"; then
  c_info "Adding theme variables to $hypr"
  cat >>"$hypr" <<'EOF'

-- Dark theme (added by homeconf/arch/steps/theme.sh)
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_QPA_PLATFORMTHEME_QT6", "qt6ct")
hl.env("GTK_THEME", "Adwaita:dark")
EOF
fi

systemctl --user restart xdg-desktop-portal 2>/dev/null || true
