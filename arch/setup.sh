#!/usr/bin/env bash
# =============================================================================
#  setup.sh - Arch Linux install (Hyprland + X11 gaming session), step by step
#
#  Each step is its own script in steps/, with its packages AND its configs
#  (symlinked from arch/config). Run a step alone for a partial install:
#    ./steps/hyprland.sh
#  setup.sh runs them in order and asks before each one.
#
#  Steps (in order):
#    core      multilib, yay, linux-zen, NVIDIA, Vulkan, network, hosts, ssh-agent, keyring
#    audio     PipeWire + WirePlumber (no audio suspension)
#    hyprland  Hyprland desktop: waybar, swaync, rofi, kitty, dolphin + configs
#    x11       X11 / i3 gaming session on the login screen + configs
#    gaming    steam, proton, prism, gamemode, mangohud, controllers
#    dev       dev tools, docker, virt-manager, zsh + oh-my-zsh + p10k, ~/.zshrc
#    apps      librewolf, discord, media, OBS, 3D printing
#    theme     dark theme everywhere (GTK 3/4, Qt5/6, KDE apps, Papirus) + configs
#    laptop    optimus-manager (X11 only) + watercooler-manager + external
#              display profiles (arandr/autorandr, wdisplays/kanshi). Asked
#              with a default of "no", unless --laptop.
#
#  Usage:
#    ./setup.sh                          go through every step, asking for each
#    ./setup.sh hyprland theme           only these steps (still asking)
#    ./setup.sh --skip dev,apps          every step except these
#    ./setup.sh --laptop                 every step, the laptop one included
#    ./setup.sh -y                       no questions: run every step (not laptop)
#    ./setup.sh --list                   list the steps
#
#  At each question: y = run it, n = skip it, q = stop here.
#
#  Options:
#    -y, --yes               do not ask before each step
#    --laptop                run the laptop step (default answer: yes)
#    --confirm               let pacman/yay ask before installing (default: no prompts)
#    --no-nvidia             core step: do not install the NVIDIA driver
#    --no-x11-gaming         same as --skip x11
#    --wallpaper PATH        x11 step: wallpaper of the session (default: hyprpaper's)
#    --dm sddm|ly            x11 step: display manager to install if there is none
#    --uninstall-x11-gaming  remove the X11 gaming session and exit
#
#  The bootloader (GRUB) is never touched.
#  Run as your normal user (sudo is used where needed).
#  Every step is idempotent: re-running it is safe.
# =============================================================================
# shellcheck source=lib/common.sh
source "$(dirname "$(readlink -f "$0")")/lib/common.sh"

ALL_STEPS=(core audio hyprland x11 gaming dev apps theme laptop)
OPTIONAL_STEPS=(laptop)   # asked with a default of "no", unless --laptop

ASK=1
DO_LAPTOP=0
UNINSTALL_X11=0
SELECTED=()
SKIPPED=()
CORE_ARGS=()
X11_ARGS=()

summary() { sed -n '3s/^#  [^ ]* - //p' "$STEPS_DIR/$1.sh"; }
is_step() { local s; for s in "${ALL_STEPS[@]}"; do [ "$s" = "$1" ] && return 0; done; return 1; }
in_list() { local x="$1"; shift; local s; for s in "$@"; do [ "$s" = "$x" ] && return 0; done; return 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --list)      for s in "${ALL_STEPS[@]}"; do printf '%-9s %s\n' "$s" "$(summary "$s")"; done; exit 0 ;;
    --skip)      [ $# -ge 2 ] || die "--skip needs a list of steps"; shift
                 IFS=, read -ra more <<<"$1"; SKIPPED+=("${more[@]}") ;;
    -y|--yes)    ASK=0 ;;
    --laptop)    DO_LAPTOP=1 ;;
    --confirm)   export HOMECONF_CONFIRM=1 ;;
    --no-nvidia) CORE_ARGS+=(--no-nvidia) ;;
    --no-x11-gaming) SKIPPED+=(x11) ;;
    --wallpaper) [ $# -ge 2 ] || die "--wallpaper needs a path"; shift; X11_ARGS+=(--wallpaper "$1") ;;
    --dm)        [ $# -ge 2 ] || die "--dm needs sddm or ly"; shift; X11_ARGS+=(--dm "$1") ;;
    --uninstall-x11-gaming) UNINSTALL_X11=1 ;;
    -h|--help)   usage ;;
    -*)          die "Unknown option: $1 (see --help)" ;;
    *)           is_step "$1" || die "Unknown step: $1 (see --list)"; SELECTED+=("$1") ;;
  esac
  shift
done
for s in "${SKIPPED[@]}"; do is_step "$s" || die "Unknown step in --skip: $s"; done

if [ "$UNINSTALL_X11" -eq 1 ]; then
  exec "$STEPS_DIR/x11.sh" --uninstall
fi

if [ "$ASK" -eq 1 ] && [ ! -t 0 ]; then
  die "No terminal to ask questions on: use --yes to run without asking."
fi

# Steps to go through, in the canonical order. A step named on the command line
# or enabled by its option defaults to "yes", other optional ones to "no".
RUN=()      # steps to offer
DEFAULT=()  # y / n, per step in RUN
for s in "${ALL_STEPS[@]}"; do
  in_list "$s" "${SKIPPED[@]}" && continue
  if [ ${#SELECTED[@]} -gt 0 ]; then
    in_list "$s" "${SELECTED[@]}" || { [ "$s" = laptop ] && [ "$DO_LAPTOP" -eq 1 ]; } || continue
    def=y
  elif in_list "$s" "${OPTIONAL_STEPS[@]}"; then
    if [ "$s" = laptop ] && [ "$DO_LAPTOP" -eq 1 ]; then def=y; else def=n; fi
    # Without questions, an optional step only runs when asked for
    [ "$ASK" -eq 1 ] || [ "$def" = y ] || continue
  else
    def=y
  fi
  RUN+=("$s"); DEFAULT+=("$def")
done
[ ${#RUN[@]} -gt 0 ] || die "Nothing to do."


# ask <question> <default y|n>  -> 0 = yes, 1 = no, 2 = quit
ask() {
  local reply hint
  [ "$2" = y ] && hint="[Y/n/q]" || hint="[y/N/q]"
  while true; do
    read -r -p "$(printf '\e[1;36m??\e[0m %s %s ' "$1" "$hint")" reply || return 2
    case "${reply:-$2}" in
      [yY]|[yY][eE][sS]) return 0 ;;
      [nN]|[nN][oO])     return 1 ;;
      [qQ])              return 2 ;;
    esac
  done
}

c_info "Steps: ${RUN[*]}"
sudo -v   # ask for the password once, up front

DONE=() SKIP=() FAILED=()
total=${#RUN[@]}
for i in "${!RUN[@]}"; do
  s="${RUN[$i]}"
  c_step "[$((i + 1))/$total] $s - $(summary "$s")"
  if [ "$ASK" -eq 1 ]; then
    rc=0; ask "Run the $s step?" "${DEFAULT[$i]}" || rc=$?
    if [ "$rc" -eq 1 ]; then SKIP+=("$s"); continue; fi
    if [ "$rc" -eq 2 ]; then c_warn "Stopped before $s."; break; fi
  fi

  args=()   # extra options a step gets from setup.sh
  case "$s" in
    core) args=("${CORE_ARGS[@]}") ;;
    x11)  args=("${X11_ARGS[@]}") ;;
  esac
  if "$STEPS_DIR/$s.sh" "${args[@]}"; then
    DONE+=("$s")
  else
    FAILED+=("$s")
    c_warn "The $s step failed."
    if [ "$ASK" -eq 0 ]; then break; fi
    ask "Go on with the next steps?" n || break
  fi
done

c_step "Summary"
[ ${#DONE[@]} -eq 0 ]   || c_info "done:    ${DONE[*]}"
[ ${#SKIP[@]} -eq 0 ]   || c_info "skipped: ${SKIP[*]}"
[ ${#FAILED[@]} -eq 0 ] || c_warn "failed:  ${FAILED[*]} (re-run with: ./setup.sh ${FAILED[*]})"
c_info "Log out and back in (or reboot) so the shell, groups and theme variables apply."
[ ${#FAILED[@]} -eq 0 ]
