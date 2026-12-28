# shellcheck shell=bash
# =============================================================================
#  lib/common.sh - shared by setup.sh and steps/*.sh (sourced, never run)
# =============================================================================
set -euo pipefail

ARCH_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"   # .../homeconf/arch
HOMECONF_DIR="$(dirname "$ARCH_DIR")"                                          # .../homeconf
CONFIG_SRC="$ARCH_DIR/config"
STEPS_DIR="$ARCH_DIR/steps"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"

# pacman/yay prompts: off, unless --confirm (setup.sh exports HOMECONF_CONFIRM=1)
NOCONFIRM=(--noconfirm)
[ "${HOMECONF_CONFIRM:-0}" != 1 ] || NOCONFIRM=()

c_step()  { printf '\n\e[1;35m==> %s\e[0m\n' "$*"; }
c_info()  { printf '\e[1;35m::\e[0m %s\n' "$*"; }
c_warn()  { printf '\e[1;33m!!\e[0m %s\n' "$*" >&2; }
die()     { printf '\e[1;31mxx\e[0m %s\n' "$*" >&2; exit 1; }
# Help = the header comment of the running script
usage()   { sed -n '2,/^# ====/{/^# ====/!p}' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

# common_opt <arg>: options every step accepts. Returns 1 if <arg> is not one.
common_opt() {
  case "$1" in
    --confirm) NOCONFIRM=() ;;
    -h|--help) usage ;;
    *) return 1 ;;
  esac
}

[ "$(id -u)" -ne 0 ] || die "Run as your normal user, not root (sudo is used when needed)."
command -v pacman >/dev/null || die "pacman not found - this is for Arch Linux."
USER_NAME="$(id -un)"

# ----------------------------------------------------------------------------
# Packages
# ----------------------------------------------------------------------------
# Refresh the package databases and upgrade, once per step. Mirrors delete old
# package files: installing from a stale database ends in 404 errors. Always a
# full -Syu, never -Sy alone (partial upgrades are unsupported on Arch).
SYNCED=0
sync_system() {
  [ "$SYNCED" -eq 0 ] || return 0
  c_info "Refreshing the package databases, upgrading the system"
  sudo pacman -Syu "${NOCONFIRM[@]}"
  SYNCED=1
}

pac() {
  sync_system
  sudo pacman -S --needed "${NOCONFIRM[@]}" "$@"
}

pkgs() { # pkgs <name>...   repo or AUR, through yay (installed by the core step)
  [ $# -gt 0 ] || return 0
  sync_system
  c_info "Installing: $*"
  if command -v yay >/dev/null; then
    yay -S --needed "${NOCONFIRM[@]}" "$@"
  else
    c_warn "yay is not installed (core step): AUR packages will fail."
    pac "$@"
  fi
}

# ----------------------------------------------------------------------------
# Config links
# link <src> <dest>: make <dest> a symlink to <src> (the repo copy).
# Relative <src> are under arch/config/.
#  - <dest> already links to <src>            -> nothing to do
#  - <src> is itself a symlink to <dest>      -> old "repo -> home" layout: the real
#    files are moved INTO the repo, then <dest> becomes a link to them
#  - <dest> exists otherwise                  -> backed up as <dest>.bak-<date>
# ----------------------------------------------------------------------------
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

# sudo_write <path> <mode>   (content on stdin)
sudo_write() {
  sudo mkdir -p "$(dirname "$1")"
  sudo tee "$1" >/dev/null
  sudo chmod "$2" "$1"
}
