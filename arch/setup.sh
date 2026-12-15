#!/usr/bin/env bash
# =============================================================================
#  setup.sh - Arch Linux workstation install (Hyprland + optional X11 gaming)
#
#  Steps (run in this order; all of them by default):
#    system       multilib, yay, kernel (linux-zen), NVIDIA, network, ssh-agent, keyring
#    audio        PipeWire + WirePlumber (no audio suspension)
#    interface    Hyprland desktop: waybar, swaync, rofi, kitty, dolphin...
#    dev          dev tools, zsh + oh-my-zsh + powerlevel10k
#    accessories  browser, discord, media, 3D printing...
#    gaming       steam, proton, gamemode... + X11/i3 gaming session (login screen)
#    theme        dark theme everywhere (GTK 3/4, Qt5/6, KDE, portals, Papirus)
#    links        symlink ~/.config/* (and ~/.zshrc) to the files in this repo
#
#  Usage:
#    ./setup.sh                          run every step
#    ./setup.sh gaming theme             run only these steps
#    ./setup.sh --skip dev,accessories   run every step except these
#    ./setup.sh --list                   list the steps
#
#  Options:
#    --confirm               let pacman/yay ask before installing (default: no prompts)
#    --no-nvidia             do not install the NVIDIA driver
#    --no-x11-gaming         gaming step: install apps only, no X11/i3 session
#    --wallpaper PATH        wallpaper for the X11 session (default: hyprpaper's)
#    --uninstall-x11-gaming  remove the X11 gaming session and exit
#
#  The bootloader (GRUB) is never touched.
#  Run as your normal user (sudo is used where needed).
#  Every step is idempotent: re-running it is safe.
# =============================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"   # .../homeconf/arch
HOMECONF_DIR="$(dirname "$REPO_DIR")"                                       # .../homeconf
CONFIG_SRC="$REPO_DIR/config"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"

ALL_STEPS=(system audio interface dev accessories gaming theme links)

# ----------------------------------------------------------------------------
# Packages, per step. Everything is installed through yay (repo + AUR alike).
# ----------------------------------------------------------------------------
PKGS_SYSTEM=(
  base-devel git openssh xdg-user-dirs
  linux-zen linux-zen-headers
  networkmanager network-manager-applet nm-connection-editor openvpn networkmanager-openvpn
  gnome-keyring libsecret seahorse
  zsh btop bleachbit gparted
)
PKGS_NVIDIA=(nvidia-open-dkms nvidia-utils lib32-nvidia-utils nvidia-settings)
PKGS_AUDIO=(pipewire pipewire-audio pipewire-alsa pipewire-pulse wireplumber pavucontrol)
PKGS_INTERFACE=(
  hyprland hyprpaper uwsm xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
  waybar swaync rofi kitty dolphin
  grim slurp wl-clipboard playerctl brightnessctl
  gwenview kimageformats qt5-imageformats imlib2 dconf-editor
  hyprmod
)
PKGS_DEV=(dbeaver jetbrains-toolbox platformio github-cli claude-code)
PKGS_ACCESSORIES=(
  librewolf discord
  vlc vlc-plugin-ffmpeg ffmpeg obs-studio
  bambu-studio solidcraft-bin
)
PKGS_GAMING=(
  steam protonup-qt prismlauncher
  gamemode lib32-gamemode mangohud lib32-mangohud
  joystick evtest
)
PKGS_THEME=(
  gnome-themes-extra breeze breeze-gtk papirus-icon-theme
  qt6ct kvantum kconfig lxappearance
  papirus-folders
)

# ----------------------------------------------------------------------------
# Config links: "<path in arch/config or repo>|<path in $HOME>"
# Relative sources are under arch/config/. Files are linked one by one where an
# app keeps other (non versioned) state in the same directory.
# ----------------------------------------------------------------------------
LINKS=(
  "hypr|$CONFIG/hypr"
  "rofi|$CONFIG/rofi"
  "waybar|$CONFIG/waybar"
  "x11-gaming|$CONFIG/x11-gaming"
  "gtk-3.0/settings.ini|$CONFIG/gtk-3.0/settings.ini"
  "gtk-4.0/settings.ini|$CONFIG/gtk-4.0/settings.ini"
  "qt6ct/qt6ct.conf|$CONFIG/qt6ct/qt6ct.conf"
  "qt6ct/style-colors.conf|$CONFIG/qt6ct/style-colors.conf"
  "Kvantum/kvantum.kvconfig|$CONFIG/Kvantum/kvantum.kvconfig"
  "xdg-desktop-portal/hyprland-portals.conf|$CONFIG/xdg-desktop-portal/hyprland-portals.conf"
  "xdg-desktop-portal/i3-portals.conf|$CONFIG/xdg-desktop-portal/i3-portals.conf"
  "environment.d/90-dark-theme.conf|$CONFIG/environment.d/90-dark-theme.conf"
  "$HOMECONF_DIR/zsh/zshrc|$HOME/.zshrc"
)
# LibreWolf moved its profile dir to XDG; link next to whichever one is used.
if [ -d "$CONFIG/librewolf/librewolf" ]; then
  LINKS+=("librewolf/librewolf.overrides.cfg|$CONFIG/librewolf/librewolf/librewolf.overrides.cfg")
else
  LINKS+=("librewolf/librewolf.overrides.cfg|$HOME/.librewolf/librewolf.overrides.cfg")
fi

# ----------------------------------------------------------------------------
# X11 gaming session (system side; its user configs live in config/x11-gaming)
# ----------------------------------------------------------------------------
# Installed and removed by install-x11-gaming.sh (no GRUB involved)
X11_INSTALLER="$REPO_DIR/install-x11-gaming.sh"

# ----------------------------------------------------------------------------
# Options
# ----------------------------------------------------------------------------
NOCONFIRM=(--noconfirm)
DO_NVIDIA=1
DO_X11_GAMING=1
UNINSTALL_X11=0
WALLPAPER=""
SELECTED=()
SKIPPED=()

c_step()  { printf '\n\e[1;35m==> %s\e[0m\n' "$*"; }
c_info()  { printf '\e[1;35m::\e[0m %s\n' "$*"; }
c_warn()  { printf '\e[1;33m!!\e[0m %s\n' "$*" >&2; }
die()     { printf '\e[1;31mxx\e[0m %s\n' "$*" >&2; exit 1; }
usage()   { sed -n '2,/^# ====/{/^# ====/!p}' "$0" | sed 's/^# \{0,1\}//'; exit 0; }
is_step() { local s; for s in "${ALL_STEPS[@]}"; do [ "$s" = "$1" ] && return 0; done; return 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --list)                 printf '%s\n' "${ALL_STEPS[@]}"; exit 0 ;;
    --skip)                 shift; IFS=, read -ra SKIPPED <<<"${1:-}" ;;
    --confirm)              NOCONFIRM=() ;;
    --no-nvidia)            DO_NVIDIA=0 ;;
    --no-x11-gaming)        DO_X11_GAMING=0 ;;
    --no-autologin|--no-grub) die "$1 was removed: the X11 session no longer uses GRUB." ;;
    --wallpaper)            [ $# -ge 2 ] || die "--wallpaper needs a path"; shift; WALLPAPER="$1" ;;
    --uninstall-x11-gaming) UNINSTALL_X11=1 ;;
    -h|--help)              usage ;;
    -*)                     die "Unknown option: $1 (see --help)" ;;
    *)                      is_step "$1" || die "Unknown step: $1 (see --list)"; SELECTED+=("$1") ;;
  esac
  shift
done
for s in "${SKIPPED[@]}"; do is_step "$s" || die "Unknown step in --skip: $s"; done

[ "$(id -u)" -ne 0 ] || die "Run as your normal user, not root (sudo is used when needed)."
command -v pacman >/dev/null || die "pacman not found - this script is for Arch Linux."
USER_NAME="$(id -un)"

# ----------------------------------------------------------------------------
# Helpers
# ----------------------------------------------------------------------------
pac() { sudo pacman -S --needed "${NOCONFIRM[@]}" "$@"; }

pkgs() { # pkgs <name>...   repo or AUR, through yay
  [ $# -gt 0 ] || return 0
  c_info "Installing: $*"
  if command -v yay >/dev/null; then
    yay -S --needed "${NOCONFIRM[@]}" "$@"
  else
    pac "$@"
  fi
}

# link <src> <dest>: make <dest> a symlink to <src> (the repo copy).
#  - <dest> already links to <src>            -> nothing to do
#  - <src> is itself a symlink to <dest>      -> old "repo -> home" layout: the real
#    files are moved INTO the repo, then <dest> becomes a link to them
#  - <dest> exists otherwise                  -> backed up as <dest>.bak-<date>
link() {
  local src="$1" dest="$2"
  [[ "$src" = /* ]] || src="$CONFIG_SRC/$src"

  if [ -L "$dest" ] && [ "$(readlink -f "$dest")" = "$(readlink -f "$src")" ] && [ ! -L "$src" ]; then
    c_info "ok      $dest"
    return 0
  fi

  if [ -L "$src" ]; then
    if [ -e "$dest" ] && [ ! -L "$dest" ] && [ "$(readlink -f "$src")" = "$(readlink -f "$dest")" ]; then
      c_info "adopt   $dest -> repo"
      rm "$src"
      mv "$dest" "$src"
    else
      c_warn "skip    $src is a symlink to $(readlink "$src"), not a real file - fix it by hand."
      return 0
    fi
  fi

  if [ ! -e "$src" ]; then
    c_warn "skip    $src does not exist in the repo."
    return 0
  fi

  mkdir -p "$(dirname "$dest")"
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    local bak
    bak="$dest.bak-$(date +%Y%m%d_%H%M%S)"
    c_warn "backup  $dest -> $bak"
    mv "$dest" "$bak"
  fi
  ln -s "$src" "$dest"
  c_info "link    $dest -> $src"
}

# =============================================================================
# Steps
# =============================================================================
step_system() {
  c_step "System: multilib, yay, kernel, drivers, network, ssh, keyring"

  if ! grep -q '^\[multilib\]' /etc/pacman.conf; then
    c_info "Enabling the multilib repository"
    sudo sed -i '/^#\[multilib\]$/,/^#Include/ s/^#//' /etc/pacman.conf
  fi
  sudo pacman -Syu "${NOCONFIRM[@]}"
  pac "${PKGS_SYSTEM[@]}"

  if ! command -v yay >/dev/null; then
    c_info "Bootstrapping yay"
    local tmp; tmp="$(mktemp -d)"
    git clone --depth=1 https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
    (cd "$tmp/yay-bin" && makepkg -si "${NOCONFIRM[@]}")
    rm -rf "$tmp"
  fi

  if [ "$DO_NVIDIA" -eq 1 ]; then
    # Keep whatever NVIDIA kernel module is already installed (they conflict).
    if pacman -Qq nvidia nvidia-dkms nvidia-open nvidia-open-dkms 2>/dev/null | grep -q .; then
      pkgs "${PKGS_NVIDIA[@]:1}"
    else
      pkgs "${PKGS_NVIDIA[@]}"
    fi
  fi

  sudo systemctl enable --now NetworkManager.service

  mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
  touch "$HOME/.ssh/config" && chmod 600 "$HOME/.ssh/config"
  grep -q '^AddKeysToAgent' "$HOME/.ssh/config" || echo "AddKeysToAgent yes" >>"$HOME/.ssh/config"
  systemctl --user enable --now ssh-agent.socket || c_warn "Could not enable ssh-agent.socket"

  # Secret Service (libsecret) provider, used by apps to store credentials
  systemctl --user enable --now gnome-keyring-daemon.socket || c_warn "Could not enable gnome-keyring-daemon.socket"

  xdg-user-dirs-update || true
  c_info "The bootloader is not updated: if linux-zen is new, add it to your boot menu yourself"
  c_info "(GRUB: sudo grub-mkconfig -o /boot/grub/grub.cfg)."
}

step_audio() {
  c_step "Audio: PipeWire"
  pkgs "${PKGS_AUDIO[@]}"

  systemctl --user disable --now pulseaudio.socket pulseaudio.service 2>/dev/null || true
  systemctl --user enable --now pipewire.socket pipewire-pulse.socket wireplumber.service

  c_info "Disabling audio suspension in WirePlumber"
  mkdir -p "$CONFIG/wireplumber/wireplumber.conf.d"
  cat >"$CONFIG/wireplumber/wireplumber.conf.d/disable-suspend.conf" <<'EOF'
monitor.alsa.rules = [
  {
    matches = [
      {
        node.name = "~alsa_.*"
      }
    ]
    actions = {
      update-props = {
        session.suspend-timeout-seconds = 0
      }
    }
  }
]
EOF
  systemctl --user restart pipewire pipewire-pulse wireplumber || true
  pactl info 2>/dev/null | grep 'Server Name' || true
}

step_interface() {
  c_step "Interface: Hyprland desktop"
  pkgs "${PKGS_INTERFACE[@]}"
  mkdir -p "$HOME/Pictures/Screenshots"
}

step_dev() {
  c_step "Dev: tools and shell"
  pkgs "${PKGS_DEV[@]}"

  if [ ! -d "$HOME/.oh-my-zsh" ]; then
    c_info "Installing oh-my-zsh"
    RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
      sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
  fi
  local p10k="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/themes/powerlevel10k"
  [ -d "$p10k" ] || git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "$p10k"

  if [ "$(basename "$(getent passwd "$USER_NAME" | cut -d: -f7)")" != zsh ]; then
    c_info "Setting zsh as login shell"
    sudo chsh -s "$(command -v zsh)" "$USER_NAME"
  fi
  # ~/.zshrc itself is linked to the repo by the "links" step.
}

step_accessories() {
  c_step "Accessories"
  pkgs "${PKGS_ACCESSORIES[@]}"
}

step_gaming() {
  c_step "Gaming: apps"
  grep -q '^\[multilib\]' /etc/pacman.conf || die "multilib is not enabled (run the 'system' step first)."
  pkgs "${PKGS_GAMING[@]}"
  sudo usermod -aG gamemode "$USER_NAME" 2>/dev/null || true

  if [ "$DO_X11_GAMING" -eq 1 ]; then
    x11_gaming_install
  fi
}

step_theme() {
  c_step "Theme: dark everywhere"
  pkgs "${PKGS_THEME[@]}"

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
  local hypr="$CONFIG/hypr/hyprland.lua"
  if [ -f "$hypr" ] && ! grep -q 'QT_QPA_PLATFORMTHEME' "$hypr"; then
    c_info "Adding theme variables to $hypr"
    cat >>"$hypr" <<'EOF'

-- Dark theme (added by homeconf/arch/setup.sh)
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_QPA_PLATFORMTHEME_QT6", "qt6ct")
hl.env("GTK_THEME", "Adwaita:dark")
EOF
  fi

  # GTK settings.ini, qt6ct, Kvantum, portals, environment.d and LibreWolf
  # come from arch/config and are linked by the "links" step.
  systemctl --user restart xdg-desktop-portal 2>/dev/null || true
}

step_links() {
  c_step "Links: ~/.config -> $CONFIG_SRC"
  local entry
  for entry in "${LINKS[@]}"; do
    link "${entry%%|*}" "${entry#*|}"
  done
  systemctl --user daemon-reload 2>/dev/null || true   # environment.d
}

# =============================================================================
# X11 gaming session: delegated to install-x11-gaming.sh
#   adds "i3 (X11 Gaming)" to the login screen; i3 + picom + polybar + dunst
#   mirroring hyprland.lua / waybar / swaync. No GRUB entry.
# =============================================================================
x11_gaming_uninstall() {
  c_step "Removing the X11 gaming session"
  "$X11_INSTALLER" --uninstall
}

x11_gaming_install() {
  c_step "Gaming: X11 / i3 session"
  local args=()
  [ -n "$WALLPAPER" ] && args+=(--wallpaper "$WALLPAPER")
  "$X11_INSTALLER" "${args[@]}"
}

# =============================================================================
# Main
# =============================================================================
if [ "$UNINSTALL_X11" -eq 1 ]; then
  x11_gaming_uninstall
  exit 0
fi

[ ${#SELECTED[@]} -gt 0 ] || SELECTED=("${ALL_STEPS[@]}")

RUN=()
for s in "${ALL_STEPS[@]}"; do            # always keep the canonical order
  want=0 skip=0
  for x in "${SELECTED[@]}"; do [ "$x" = "$s" ] && want=1; done
  for x in "${SKIPPED[@]}";  do [ "$x" = "$s" ] && skip=1; done
  [ "$want" -eq 1 ] && [ "$skip" -eq 0 ] && RUN+=("$s")
done
[ ${#RUN[@]} -gt 0 ] || die "Nothing to do."

c_info "Steps: ${RUN[*]}"
sudo -v   # ask for the password once, up front
for s in "${RUN[@]}"; do
  "step_$s"
done

c_step "Done"
c_info "Log out and back in (or reboot) so the shell, groups and theme variables apply."
