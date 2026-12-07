#!/usr/bin/env bash

set -e

CONFIG="$HOME/.config"

echo "=================================="
echo " Applying system-wide dark theme"
echo "=================================="

# 1. GTK
echo "[1/5] Configuring GTK..."

if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
    gsettings set org.gnome.desktop.interface gtk-theme 'Adwaita-dark'
    gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark'
fi

for dir in "$CONFIG/gtk-3.0" "$CONFIG/gtk-4.0"; do
    mkdir -p "$dir"

    cat > "$dir/settings.ini" <<EOF
[Settings]
gtk-application-prefer-dark-theme=1
gtk-theme-name=Adwaita-dark
gtk-icon-theme-name=Papirus-Dark
EOF
done

# 2. KDE / Dolphin
echo "[2/5] Configuring KDE and Dolphin..."

mkdir -p "$CONFIG"

cat > "$CONFIG/kdeglobals" <<EOF
[General]
ColorScheme=BreezeDark

[UiSettings]
ColorScheme=BreezeDark

[Icons]
Theme=Papirus-Dark
EOF

# 3. Qt6
echo "[3/5] Configuring Qt6..."

mkdir -p "$CONFIG/qt6ct"

if command -v qt6ct >/dev/null 2>&1; then
    echo "qt6ct installed."
    echo "Select a dark palette in qt6ct."
fi

# 4. Papirus Magenta
echo "[4/5] Configuring Papirus..."

if command -v papirus-folders >/dev/null 2>&1; then
    papirus-folders -C magenta --theme Papirus-Dark
else
    echo "WARNING: papirus-folders is not installed."
fi

# 5. Dolphin
echo "[5/5] Configuring Dolphin..."

mkdir -p "$CONFIG"

if [ -f "$CONFIG/dolphinrc" ]; then
    if grep -q '^\[UiSettings\]' "$CONFIG/dolphinrc"; then
        sed -i '/^\[UiSettings\]/,/^\[/{s/^ColorScheme=.*/ColorScheme=BreezeDark/;}' "$CONFIG/dolphinrc"
        if ! grep -q '^ColorScheme=' "$CONFIG/dolphinrc"; then
            sed -i '/^\[UiSettings\]/a ColorScheme=BreezeDark' "$CONFIG/dolphinrc"
        fi
    else
        printf '\n[UiSettings]\nColorScheme=BreezeDark\n' >> "$CONFIG/dolphinrc"
    fi
else
    cat > "$CONFIG/dolphinrc" <<EOF

# 6. Dolphin folder previews
echo "[6/6] Disabling Dolphin previews..."

DOLPHIN_VIEW="$CONFIG/dolphinrc"

# Disable inline previews in KDE file dialogs
kwriteconfig6 --file kdeglobals \
    --group "KFileDialog Settings" \
    --key "Show Inline Previews" false

kwriteconfig6 --file kdeglobals \
    --group "KFileDialog Settings" \
    --key "Show Preview" false
# 6. LibreWolf
echo "[6/6] Configuring LibreWolf..."

# Ensure GTK dark theme and Papirus icons are applied
if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
    gsettings set org.gnome.desktop.interface gtk-theme 'Adwaita-dark'
    gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark'
fi

# Configure XDG desktop portals
PORTAL_DIR="$CONFIG/xdg-desktop-portal"
mkdir -p "$PORTAL_DIR"

cat > "$PORTAL_DIR/portals.conf" <<EOF
[preferred]
default=hyprland;gtk
org.freedesktop.impl.portal.Settings=gtk
org.freedesktop.impl.portal.FileChooser=gtk
EOF

# Configure LibreWolf user.js
LIBREWOLF_DIR="$HOME/.librewolf"

if [ -d "$LIBREWOLF_DIR" ]; then
    cat > "$LIBREWOLF_DIR/user.js" <<EOF
// Force dark system appearance
user_pref("ui.systemUsesDarkTheme", 1);

// Use native XDG file picker
user_pref("widget.use-xdg-desktop-portal.file-picker", 1);
EOF
    echo "LibreWolf configuration applied."
else
    echo "LibreWolf profile directory not found."
    echo "Configure about:config manually if LibreWolf uses another profile."
fi

# Restart desktop portal
if command -v systemctl >/dev/null 2>&1; then
    systemctl --user restart xdg-desktop-portal 2>/dev/null || true
fi

[UiSettings]
ColorScheme=BreezeDark
EOF
fi

echo
echo "=================================="
echo " Dark theme configuration applied"
echo "=================================="
echo
echo "GTK:          Adwaita Dark"
echo "KDE/Dolphin:  Breeze Dark"
echo "Icons:        Papirus Dark"
echo "Folders:      Magenta"
echo
echo "IMPORTANT: Add these settings to your Hyprland Lua config:"
echo
echo 'env = {'
echo '    "QT_QPA_PLATFORMTHEME,qt6ct",'
echo '    "QT_QPA_PLATFORMTHEME_QT6,qt6ct",'
echo '}'
echo
echo "Then configure a dark palette in qt6ct."
echo "Restart Hyprland and Dolphin."
echo "=================================="
