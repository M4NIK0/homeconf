#!/usr/bin/env bash
# =============================================================================
#  steps/x11.sh - X11 / i3 gaming session next to Hyprland (login screen entry)
#
#  Mirrors hyprland.lua (i3 + picom + polybar-as-waybar + dunst-as-swaync), for
#  full Steam Input support (Steam needs X11 to see which game window is focused).
#  The session configs are versioned in arch/config/x11-gaming and symlinked
#  to ~/.config/x11-gaming: edit them in the repo.
#
#  The session is picked at the login screen: adds an "i3 (X11 Gaming)" entry to
#  /usr/share/xsessions, listed next to Hyprland by your display manager.
#  If no display manager is enabled, SDDM is installed (or ly with --dm ly).
#  The bootloader (GRUB) is never touched.
#
#  Usage:
#    ./steps/x11.sh                     install (SDDM if no display manager yet)
#    ./steps/x11.sh --dm ly             use the minimal TUI greeter ly instead
#    ./steps/x11.sh --wallpaper PATH    wallpaper for the session (default: hyprpaper's)
#    ./steps/x11.sh --uninstall         remove the session (and old tty1 hooks)
#    ./steps/x11.sh --confirm           let pacman/yay ask before installing
# =============================================================================
# shellcheck source=../lib/common.sh
source "$(dirname "$(readlink -f "$0")")/../lib/common.sh"

CFG_DIR="$CONFIG/x11-gaming"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/x11-gaming"
# Left by older versions of this script (tty1 / GRUB mode). The tty1 hooks are
# cleaned up; the GRUB entry is only reported, never edited.
LEGACY_GRUB_SCRIPT="/etc/grub.d/11_linux_x11_gaming"
GETTY_WRAPPER="/usr/local/bin/x11-gaming-getty"
GETTY_DROPIN_DIR="/etc/systemd/system/getty@tty1.service.d"
GETTY_DROPIN="$GETTY_DROPIN_DIR/x11-gaming-autologin.conf"
MARK_BEGIN="# >>> x11-gaming >>>"
MARK_END="# <<< x11-gaming <<<"
FISH_HOOK="$CONFIG/fish/conf.d/x11-gaming.fish"
XSESSION_FILE="/usr/share/xsessions/i3-x11-gaming.desktop"
XSESSION_WRAPPER="/usr/local/bin/x11-gaming-session"

PKGS=(
  # Xorg
  xorg-server xorg-xinit xorg-xauth xorg-xrandr xorg-xset xorg-setxkbmap xf86-input-libinput
  # i3 session (picom = decoration/animations, polybar = waybar, dunst = swaync)
  i3-wm autotiling picom polybar dunst xwallpaper numlockx
  # helpers used by the keybinds and the bar (waybar scripts need fzf, pactl, ...)
  maim xclip xdotool jq rofi network-manager-applet playerctl brightnessctl kitty
  libnotify libpulse fzf pacman-contrib bluez-utils ttf-googlesanscode-nerd
  # Steam Input: udev rules for Valve controllers + /dev/uinput
  steam-devices
)

DM_CHOICE="sddm" # used only if no display manager is enabled yet
UNINSTALL=0
WALLPAPER=""

while [ $# -gt 0 ]; do
  case "$1" in
    --dm)        [ $# -ge 2 ] || die "--dm needs sddm or ly"; shift; DM_CHOICE="$1"
                 case "$DM_CHOICE" in sddm|ly) ;; *) die "--dm must be sddm or ly" ;; esac ;;
    --uninstall) UNINSTALL=1 ;;
    --wallpaper) [ $# -ge 2 ] || die "--wallpaper needs a path"; shift; WALLPAPER="$1" ;;
    *) common_opt "$1" || die "Unknown option: $1 (see --help)" ;;
  esac
  shift
done

# ---------------------------------------------------------------------------
# Old tty1 hooks (from the removed GRUB mode)
# ---------------------------------------------------------------------------
profile_files() { # files we may have touched
  local z="${ZDOTDIR:-$HOME}"
  printf '%s\n' "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile" "$z/.zprofile"
}
remove_block() {
  [ -f "$1" ] && sed -i --follow-symlinks "/^$MARK_BEGIN\$/,/^$MARK_END\$/d" "$1" || true
}
remove_tty1_hooks() {
  local f
  if [ -f "$GETTY_DROPIN" ] || [ -f "$GETTY_WRAPPER" ]; then
    c_info "Removing the old tty1 autologin"
    sudo rm -f "$GETTY_DROPIN" "$GETTY_WRAPPER"
    sudo rmdir "$GETTY_DROPIN_DIR" 2>/dev/null || true
  fi
  while read -r f; do remove_block "$f"; done < <(profile_files)
  rm -f "$FISH_HOOK"
}
warn_legacy_grub() {
  [ -e "$LEGACY_GRUB_SCRIPT" ] || return 0
  c_warn "An old 'X11 Gaming' GRUB entry generator is still installed: $LEGACY_GRUB_SCRIPT"
  c_warn "This script does not touch GRUB. To remove the entry yourself:"
  c_warn "  sudo rm $LEGACY_GRUB_SCRIPT && sudo grub-mkconfig -o /boot/grub/grub.cfg"
}

# ---------------------------------------------------------------------------
# Uninstall
# ---------------------------------------------------------------------------
if [ "$UNINSTALL" -eq 1 ]; then
  c_step "X11: removing the gaming session"
  sudo rm -f "$XSESSION_FILE" "$XSESSION_WRAPPER"
  remove_tty1_hooks
  sudo systemctl daemon-reload
  warn_legacy_grub
  c_info "Done. Configs kept in $CFG_DIR, packages and display manager left installed."
  exit 0
fi

c_step "X11: i3 gaming session"

# ---------------------------------------------------------------------------
# 1. Packages
# ---------------------------------------------------------------------------
pkgs "${PKGS[@]}"

# ---------------------------------------------------------------------------
# 2. User configs: symlink the repo copies (arch/config) into ~/.config
# ---------------------------------------------------------------------------
c_info "Configs"
link x11-gaming "$CFG_DIR"
# Portal backends when XDG_CURRENT_DESKTOP=i3 (gtk instead of hyprland/kde)
link xdg-desktop-portal/i3-portals.conf "$CONFIG/xdg-desktop-portal/i3-portals.conf"
link environment.d/90-dark-theme.conf "$CONFIG/environment.d/90-dark-theme.conf"
# polybar reuses the waybar scripts, rofi is shared with Hyprland
link waybar "$CONFIG/waybar"
link rofi "$CONFIG/rofi"
mkdir -p "$HOME/Pictures/Screenshots" "$HOME/.local/share"

# Wallpaper: machine-local override read by xinitrc. Without it the session
# uses the first image of hyprpaper.conf, like Hyprland.
if [ -n "$WALLPAPER" ]; then
  [ -f "$WALLPAPER" ] || c_warn "Wallpaper $WALLPAPER does not exist (yet)."
  mkdir -p "$STATE_DIR"
  readlink -f "$WALLPAPER" >"$STATE_DIR/wallpaper"
  c_info "Wallpaper: $WALLPAPER"
fi

# ---------------------------------------------------------------------------
# 3. Register the X11 session for the display manager
# ---------------------------------------------------------------------------
# Session launcher (the display manager starts X itself; we reuse the xinitrc)
sudo_write "$XSESSION_WRAPPER" 755 <<'EOF'
#!/bin/sh
# Started by the display manager for "i3 (X11 Gaming)". Installed by homeconf/arch/steps/x11.sh
s="$HOME/.config/x11-gaming/xinitrc"
[ -x "$s" ] && exec "$s"
exec i3   # fallback if the per-user config is missing
EOF
sudo_write "$XSESSION_FILE" 644 <<EOF
[Desktop Entry]
Name=i3 (X11 Gaming)
Comment=i3 on Xorg mirroring the Hyprland setup (full Steam Input)
Exec=$XSESSION_WRAPPER
TryExec=$XSESSION_WRAPPER
Type=Application
DesktopNames=i3
EOF
c_info "Session added: $XSESSION_FILE"

ls /usr/share/wayland-sessions/hyprland*.desktop >/dev/null 2>&1 \
  || c_warn "No Hyprland session file in /usr/share/wayland-sessions - run the hyprland step."

# Display manager: keep the one you have, otherwise install one
current_dm=$(basename "$(readlink /etc/systemd/system/display-manager.service 2>/dev/null)" 2>/dev/null || true)
[ -z "$current_dm" ] && ls /etc/systemd/system/*.wants/ly*.service >/dev/null 2>&1 && current_dm="ly"
if [ -n "$current_dm" ]; then
  c_info "Display manager already enabled: $current_dm (keeping it)"
else
  c_info "No display manager enabled - installing $DM_CHOICE"
  case "$DM_CHOICE" in
    sddm)
      pac sddm
      sudo systemctl enable sddm.service ;;
    ly)
      pac ly
      if [ -f /usr/lib/systemd/system/ly@.service ]; then
        sudo systemctl disable getty@tty2.service 2>/dev/null || true
        sudo systemctl enable ly@tty2.service
      else
        sudo systemctl enable ly.service
      fi ;;
  esac
  sudo systemctl set-default graphical.target
  # French keyboard on the login screen too (X11 keymap used by SDDM/ly)
  sudo localectl set-x11-keymap fr || true
fi

# Remove the tty1 hooks of an older install so they don't clash
remove_tty1_hooks
sudo systemctl daemon-reload

c_info "At the login screen pick 'i3 (X11 Gaming)' or 'Hyprland' in the session menu."
c_info "The display manager remembers your last choice. SUPER+Shift+E = log out."
case "$current_dm" in
  sddm*|ly*|lightdm*|gdm*|"") ;;
  *) c_warn "Check that $current_dm lists X11 sessions; if not, install sddm or ly instead." ;;
esac
if [ -z "$current_dm" ]; then
  c_warn "If you start Hyprland from your shell profile (exec Hyprland on tty1), remove that line:"
  c_warn "the display manager now launches it."
fi
warn_legacy_grub
