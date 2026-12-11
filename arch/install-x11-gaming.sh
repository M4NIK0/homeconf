#!/usr/bin/env bash
# =============================================================================
#  install-x11-gaming.sh
#  Adds an X11 + i3 "gaming" session next to Hyprland on Arch Linux, mirroring
#  hyprland.lua (i3 + picom + polybar-as-waybar + dunst-as-swaync), for full
#  Steam Input support (Steam needs X11 to see which game window is focused).
#  The session configs are versioned in arch/config/x11-gaming and symlinked
#  to ~/.config/x11-gaming: edit them in the repo.
#
#  The session is picked at the login screen: adds an "i3 (X11 Gaming)" entry to
#  /usr/share/xsessions, listed next to Hyprland by your display manager.
#  If no display manager is enabled, SDDM is installed (or ly with --dm ly).
#  The bootloader (GRUB) is never touched.
#
#  Usage:
#    ./install-x11-gaming.sh                 install (SDDM if no display manager yet)
#    ./install-x11-gaming.sh --dm ly         use the minimal TUI greeter ly instead
#    ./install-x11-gaming.sh --wallpaper /path/to/img.png  (default: hyprpaper's)
#    ./install-x11-gaming.sh --uninstall     remove the session (and old tty1 hooks)
#  Run as your normal user (sudo is used where needed).
# =============================================================================
set -euo pipefail

REPO_CFG="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)/config"
CFG_DIR="$HOME/.config/x11-gaming"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/x11-gaming"
# Left by older versions of this script (tty1 / GRUB mode). The tty1 hooks are
# cleaned up; the GRUB entry is only reported, never edited.
LEGACY_GRUB_SCRIPT="/etc/grub.d/11_linux_x11_gaming"
GETTY_WRAPPER="/usr/local/bin/x11-gaming-getty"
GETTY_DROPIN_DIR="/etc/systemd/system/getty@tty1.service.d"
GETTY_DROPIN="$GETTY_DROPIN_DIR/x11-gaming-autologin.conf"
MARK_BEGIN="# >>> x11-gaming >>>"
MARK_END="# <<< x11-gaming <<<"
FISH_HOOK="$HOME/.config/fish/conf.d/x11-gaming.fish"
XSESSION_FILE="/usr/share/xsessions/i3-x11-gaming.desktop"
XSESSION_WRAPPER="/usr/local/bin/x11-gaming-session"

PKGS=(
  # Xorg
  xorg-server xorg-xinit xorg-xauth xorg-xrandr xorg-xset xorg-setxkbmap xf86-input-libinput
  # i3 session (picom = decoration/animations, polybar = waybar, dunst = swaync)
  i3-wm autotiling picom polybar dunst feh numlockx
  # helpers used by the keybinds and the bar (waybar scripts need fzf, pactl, ...)
  maim xclip xdotool rofi network-manager-applet playerctl brightnessctl kitty
  libnotify libpulse fzf pacman-contrib bluez-utils ttf-googlesanscode-nerd
  # Steam Input: udev rules for Valve controllers + /dev/uinput
  steam-devices
)

DM_CHOICE="sddm" # used only if no display manager is enabled yet
UNINSTALL=0
WALLPAPER=""

c_info()  { printf '\e[1;35m::\e[0m %s\n' "$*"; }
c_warn()  { printf '\e[1;33m!!\e[0m %s\n' "$*" >&2; }
die()     { printf '\e[1;31mxx\e[0m %s\n' "$*" >&2; exit 1; }
usage()   { sed -n '2,/^# ====/{/^# ====/!p}' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

while [ $# -gt 0 ]; do
  case "$1" in
    --grub|--no-autologin) die "$1 was removed: this script no longer touches GRUB." ;;
    --dm)           [ $# -ge 2 ] || die "--dm needs sddm or ly"; shift; DM_CHOICE="$1"
                    case "$DM_CHOICE" in sddm|ly) ;; *) die "--dm must be sddm or ly" ;; esac ;;
    --uninstall)    UNINSTALL=1 ;;
    --wallpaper)    [ $# -ge 2 ] || die "--wallpaper needs a path"; shift; WALLPAPER="$1" ;;
    -h|--help)      usage ;;
    *) die "Unknown option: $1 (see --help)" ;;
  esac
  shift
done

[ "$(id -u)" -ne 0 ] || die "Run as your normal user, not root (sudo is used when needed)."
command -v pacman >/dev/null || die "pacman not found - this script is for Arch Linux."

sudo_write() { # sudo_write <path> <mode>   (content on stdin)
  sudo mkdir -p "$(dirname "$1")"
  sudo tee "$1" >/dev/null
  sudo chmod "$2" "$1"
}

# ---------------------------------------------------------------------------
# Old tty1 hooks (from the removed GRUB mode)
# ---------------------------------------------------------------------------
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
profile_files() { # files we may have touched
  local z="${ZDOTDIR:-$HOME}"
  printf '%s\n' "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile" "$z/.zprofile"
}

# ---------------------------------------------------------------------------
# Uninstall
# ---------------------------------------------------------------------------
if [ "$UNINSTALL" -eq 1 ]; then
  c_info "Removing system hooks"
  sudo rm -f "$XSESSION_FILE" "$XSESSION_WRAPPER"
  remove_tty1_hooks
  sudo systemctl daemon-reload
  warn_legacy_grub
  c_info "Done. Configs kept in $CFG_DIR, packages and display manager left installed."
  exit 0
fi

# ---------------------------------------------------------------------------
# 1. Packages
# ---------------------------------------------------------------------------
c_info "Installing packages: ${PKGS[*]}"
sudo pacman -S --needed --noconfirm "${PKGS[@]}"

# ---------------------------------------------------------------------------
# 2. User configs: symlink the repo copies (arch/config) into ~/.config
# ---------------------------------------------------------------------------
link() { # link <path under arch/config> <dest>
  local src="$REPO_CFG/$1" dest="$2"
  [ -e "$src" ] || die "Missing $src - run this script from the homeconf repo."
  if [ -L "$dest" ] && [ "$(readlink -f "$dest")" = "$(readlink -f "$src")" ]; then
    return 0
  fi
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    local bak="$dest.bak-$(date +%Y%m%d_%H%M%S)"
    c_warn "Existing $dest moved to $bak"
    mv "$dest" "$bak"
  fi
  mkdir -p "$(dirname "$dest")"
  ln -s "$src" "$dest"
  c_info "Linked $dest -> $src"
}
link x11-gaming "$CFG_DIR"
# Portal backends when XDG_CURRENT_DESKTOP=i3 (gtk instead of hyprland/kde)
link xdg-desktop-portal/i3-portals.conf "$HOME/.config/xdg-desktop-portal/i3-portals.conf"
link environment.d/90-dark-theme.conf "$HOME/.config/environment.d/90-dark-theme.conf"
# polybar reuses the waybar scripts, rofi is shared with Hyprland
link waybar "$HOME/.config/waybar"
link rofi "$HOME/.config/rofi"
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
{
  # Session launcher (the display manager starts X itself; we reuse the xinitrc)
  sudo_write "$XSESSION_WRAPPER" 755 <<'EOF'
#!/bin/sh
# Started by the display manager for "i3 (X11 Gaming)". Installed by install-x11-gaming.sh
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
    || c_warn "No Hyprland session file in /usr/share/wayland-sessions - is the hyprland package installed?"

  # Display manager: keep the one you have, otherwise install one
  current_dm=$(basename "$(readlink /etc/systemd/system/display-manager.service 2>/dev/null)" 2>/dev/null || true)
  [ -z "$current_dm" ] && ls /etc/systemd/system/*.wants/ly*.service >/dev/null 2>&1 && current_dm="ly"
  if [ -n "$current_dm" ]; then
    c_info "Display manager already enabled: $current_dm (keeping it)"
  else
    c_info "No display manager enabled - installing $DM_CHOICE"
    case "$DM_CHOICE" in
      sddm)
        sudo pacman -S --needed --noconfirm sddm
        sudo systemctl enable sddm.service ;;
      ly)
        sudo pacman -S --needed --noconfirm ly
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

  echo
  c_info "All set. At the login screen pick 'i3 (X11 Gaming)' or 'Hyprland' in the session menu."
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
}
