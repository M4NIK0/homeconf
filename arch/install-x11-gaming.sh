#!/usr/bin/env bash
# =============================================================================
#  install-x11-gaming.sh
#  Adds a minimal X11 + i3 "gaming" session next to Hyprland on Arch Linux,
#  styled after your hyprland.lua, and a dedicated GRUB boot entry for it.
#
#  How it works:
#    GRUB entry "X11 Gaming"  -> kernel params: systemd.unit=multi-user.target gamingx11=1
#    tty1 (optional autologin only on that entry) -> login shell sees gamingx11=1
#    -> startx ~/.config/x11-gaming/xinitrc -> i3 + picom + dunst + i3bar
#  Normal boot entries are untouched (Hyprland / your display manager as usual).
#
#  Usage:
#    ./install-x11-gaming.sh                 install everything
#    ./install-x11-gaming.sh --no-autologin  ask for login on tty1 in gaming boot
#    ./install-x11-gaming.sh --no-grub       skip the GRUB entry
#    ./install-x11-gaming.sh --wallpaper /path/to/img.png
#    ./install-x11-gaming.sh --uninstall     remove system hooks + GRUB entry
#  Run as your normal user (sudo is used where needed).
# =============================================================================
set -euo pipefail

CFG_DIR="$HOME/.config/x11-gaming"
GRUB_SCRIPT="/etc/grub.d/11_linux_x11_gaming"
GETTY_WRAPPER="/usr/local/bin/x11-gaming-getty"
GETTY_DROPIN_DIR="/etc/systemd/system/getty@tty1.service.d"
GETTY_DROPIN="$GETTY_DROPIN_DIR/x11-gaming-autologin.conf"
GRUB_CFG="${GRUB_CFG:-/boot/grub/grub.cfg}"
MARK_BEGIN="# >>> x11-gaming >>>"
MARK_END="# <<< x11-gaming <<<"
FISH_HOOK="$HOME/.config/fish/conf.d/x11-gaming.fish"

PKGS=(
  xorg-server xorg-xinit xorg-xrandr xorg-xset xorg-setxkbmap xf86-input-libinput
  i3-wm i3status picom dunst feh maim xclip xdotool rofi
  network-manager-applet playerctl brightnessctl kitty
)

AUTOLOGIN=1
DO_GRUB=1
UNINSTALL=0
WALLPAPER=""

c_info()  { printf '\e[1;35m::\e[0m %s\n' "$*"; }
c_warn()  { printf '\e[1;33m!!\e[0m %s\n' "$*" >&2; }
die()     { printf '\e[1;31mxx\e[0m %s\n' "$*" >&2; exit 1; }
usage()   { sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

while [ $# -gt 0 ]; do
  case "$1" in
    --no-autologin) AUTOLOGIN=0 ;;
    --no-grub)      DO_GRUB=0 ;;
    --uninstall)    UNINSTALL=1 ;;
    --wallpaper)    shift; WALLPAPER="${1:-}" ;;
    -h|--help)      usage ;;
    *) die "Unknown option: $1 (see --help)" ;;
  esac
  shift
done

[ "$(id -u)" -ne 0 ] || die "Run as your normal user, not root (sudo is used when needed)."
command -v pacman >/dev/null || die "pacman not found - this script is for Arch Linux."
USER_NAME="$(id -un)"
LOGIN_SHELL="$(basename "$(getent passwd "$USER_NAME" | cut -d: -f7)")"

sudo_write() { # sudo_write <path> <mode>   (content on stdin)
  sudo mkdir -p "$(dirname "$1")"
  sudo tee "$1" >/dev/null
  sudo chmod "$2" "$1"
}

# ---------------------------------------------------------------------------
# Login-shell hook (inserted at the TOP of the profile so it runs before any
# "exec Hyprland" you may already have there)
# ---------------------------------------------------------------------------
remove_block() {
  [ -f "$1" ] && sed -i --follow-symlinks "/^$MARK_BEGIN\$/,/^$MARK_END\$/d" "$1" || true
}
add_block() { # add_block <file> <content>
  local file="$1" tmp
  remove_block "$file"
  tmp="$(mktemp)"
  { printf '%s\n%s\n%s\n' "$MARK_BEGIN" "$2" "$MARK_END"; [ -f "$file" ] && cat "$file"; } >"$tmp"
  cat "$tmp" >"$file"   # keeps symlinks / permissions
  rm -f "$tmp"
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
  sudo rm -f "$GRUB_SCRIPT" "$GETTY_WRAPPER" "$GETTY_DROPIN"
  sudo rmdir "$GETTY_DROPIN_DIR" 2>/dev/null || true
  sudo systemctl daemon-reload
  while read -r f; do remove_block "$f"; done < <(profile_files)
  rm -f "$FISH_HOOK"
  if [ -f "$GRUB_CFG" ]; then sudo grub-mkconfig -o "$GRUB_CFG"; fi
  c_info "Done. Configs kept in $CFG_DIR, packages left installed."
  exit 0
fi

# ---------------------------------------------------------------------------
# 1. Packages
# ---------------------------------------------------------------------------
c_info "Installing packages: ${PKGS[*]}"
sudo pacman -S --needed --noconfirm "${PKGS[@]}"

# ---------------------------------------------------------------------------
# 2. Wallpaper (taken from hyprpaper.conf if not given)
# ---------------------------------------------------------------------------
if [ -z "$WALLPAPER" ] && [ -f "$HOME/.config/hypr/hyprpaper.conf" ]; then
  WALLPAPER="$(grep -oE '(~|/)[^,"[:space:]]+\.(png|jpe?g|webp|bmp)' \
               "$HOME/.config/hypr/hyprpaper.conf" | head -n1 || true)"
  WALLPAPER="${WALLPAPER/#\~/$HOME}"
fi
[ -n "$WALLPAPER" ] && c_info "Wallpaper: $WALLPAPER" || c_warn "No wallpaper found (use --wallpaper PATH)."

# ---------------------------------------------------------------------------
# 3. User configs  (all isolated in ~/.config/x11-gaming, ~/.config/i3 untouched)
# ---------------------------------------------------------------------------
if [ -d "$CFG_DIR" ]; then
  bak="$CFG_DIR.bak-$(date +%Y%m%d_%H%M%S)"
  c_warn "Existing $CFG_DIR moved to $bak"
  mv "$CFG_DIR" "$bak"
fi
mkdir -p "$CFG_DIR" "$HOME/Pictures/Screenshots" "$HOME/.local/share"

# --- xinitrc -----------------------------------------------------------------
cat >"$CFG_DIR/xinitrc" <<'EOF'
#!/bin/sh
# X11 gaming session - started by startx from tty1 (see login.sh)
if [ -d /etc/X11/xinit/xinitrc.d ]; then
  for f in /etc/X11/xinit/xinitrc.d/?*.sh; do [ -x "$f" ] && . "$f"; done
  unset f
fi

unset WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE
export XDG_CURRENT_DESKTOP=i3
export XDG_SESSION_TYPE=x11
export XCURSOR_SIZE=24
export GTK_THEME=Adwaita:dark
export QT_QPA_PLATFORMTHEME=qt6ct
export COLOR_SCHEME=prefer-dark
dbus-update-activation-environment --systemd DISPLAY XAUTHORITY XDG_CURRENT_DESKTOP \
  XDG_SESSION_TYPE GTK_THEME QT_QPA_PLATFORMTHEME XCURSOR_SIZE 2>/dev/null

setxkbmap fr          # kb_layout = "fr"
xset s off -dpms      # no screen blanking mid-game

"$HOME/.config/x11-gaming/monitors.sh"
EOF
if [ -n "$WALLPAPER" ]; then
  printf '[ -f %q ] && feh --no-fehbg --bg-fill %q\n' "$WALLPAPER" "$WALLPAPER" >>"$CFG_DIR/xinitrc"
fi
echo 'exec i3 -c "$HOME/.config/x11-gaming/i3.conf"' >>"$CFG_DIR/xinitrc"
chmod +x "$CFG_DIR/xinitrc"

# --- monitors.sh (mirrors hl.monitor blocks, maps Wayland names -> X names) ---
cat >"$CFG_DIR/monitors.sh" <<'EOF'
#!/usr/bin/env bash
# Mirrors the hl.monitor() blocks of hyprland.lua.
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
EOF
chmod +x "$CFG_DIR/monitors.sh"

# --- helper scripts -----------------------------------------------------------
cat >"$CFG_DIR/screenshot.sh" <<'EOF'
#!/bin/sh
# screenshot.sh [region|full]  - saves to ~/Pictures/Screenshots and copies to clipboard
dir="$HOME/Pictures/Screenshots"; mkdir -p "$dir"
file="$dir/$(date +%Y%m%d_%H%M%S).png"
if [ "${1:-full}" = region ]; then maim -s -u "$file" || exit 1; else maim -u "$file" || exit 1; fi
xclip -selection clipboard -t image/png -i "$file"
EOF
cat >"$CFG_DIR/toggle-picom.sh" <<'EOF'
#!/bin/sh
# Toggle the compositor (kill it for the lowest input latency in games)
if pgrep -x picom >/dev/null; then
  pkill -x picom; dunstify -t 1500 "Compositor off"
else
  setsid -f picom --config "$HOME/.config/x11-gaming/picom.conf"; dunstify -t 1500 "Compositor on"
fi
EOF
chmod +x "$CFG_DIR/screenshot.sh" "$CFG_DIR/toggle-picom.sh"

# --- i3 config ------------------------------------------------------------------
cat >"$CFG_DIR/i3.conf" <<'EOF'
# i3 config mirroring hyprland.lua  (X11 gaming session)
set $mod Mod4
set $cfg ~/.config/x11-gaming
set $terminal kitty
set $fileManager dolphin
font pango:monospace 10

# ---- LOOK AND FEEL (general / decoration) ----
default_border pixel 2
default_floating_border pixel 2
gaps inner 5
gaps outer 0
#  class                 border  bg      text    indicator child_border
client.focused          #ff99ff #ff99ff #1a1a1a #ff99ff   #ff99ff
client.focused_inactive #595959 #595959 #dddddd #595959   #595959
client.unfocused        #595959 #1a1a1a #888888 #595959   #595959
client.urgent           #ff5555 #ff5555 #1a1a1a #ff5555   #ff5555

# ---- INPUT ----
focus_follows_mouse yes
mouse_warping output
floating_modifier $mod
tiling_drag modifier titlebar

# ---- AUTOSTART ----
exec --no-startup-id picom --config $cfg/picom.conf
exec --no-startup-id dunst -conf $cfg/dunstrc
exec --no-startup-id nm-applet
exec $terminal

# ---- WINDOW RULES ----
for_window [window_role="pop-up"] floating enable
for_window [window_type="dialog"] floating enable
for_window [class="^steam_app_"] border pixel 0

# ---- KEYBINDINGS ----
bindsym $mod+Return exec $terminal
bindsym $mod+b exec librewolf
bindsym $mod+Shift+a kill
bindsym $mod+d exec --no-startup-id rofi -show drun
bindsym $mod+Shift+k exec --no-startup-id xdotool getactivewindow windowkill
bindsym --release $mod+Shift+s exec --no-startup-id $cfg/screenshot.sh region
bindsym --release Print exec --no-startup-id $cfg/screenshot.sh full
bindsym $mod+e exec $fileManager
bindsym $mod+Shift+space floating toggle
bindsym $mod+j split toggle
bindsym $mod+Shift+e exec --no-startup-id i3-nagbar -t warning -m 'Leave the X11 gaming session?' -B 'Reboot (back to Hyprland)' 'systemctl reboot' -B 'Power off' 'systemctl poweroff' -B 'Exit to TTY' 'i3-msg exit'
# extras (not in hyprland.lua) handy for gaming
bindsym $mod+f fullscreen toggle
bindsym $mod+p exec --no-startup-id $cfg/toggle-picom.sh

# scroll through workspaces with mainMod + wheel
bindsym --whole-window $mod+button5 workspace next_on_output
bindsym --whole-window $mod+button4 workspace prev_on_output

# workspaces: AZERTY top row by keycode (& é " ' ( - è _ ç à)
bindcode $mod+10 workspace number 1
bindcode $mod+11 workspace number 2
bindcode $mod+12 workspace number 3
bindcode $mod+13 workspace number 4
bindcode $mod+14 workspace number 5
bindcode $mod+15 workspace number 6
bindcode $mod+16 workspace number 7
bindcode $mod+17 workspace number 8
bindcode $mod+18 workspace number 9
bindcode $mod+19 workspace number 10
bindcode $mod+Shift+10 move container to workspace number 1
bindcode $mod+Shift+11 move container to workspace number 2
bindcode $mod+Shift+12 move container to workspace number 3
bindcode $mod+Shift+13 move container to workspace number 4
bindcode $mod+Shift+14 move container to workspace number 5
bindcode $mod+Shift+15 move container to workspace number 6
bindcode $mod+Shift+16 move container to workspace number 7
bindcode $mod+Shift+17 move container to workspace number 8
bindcode $mod+Shift+18 move container to workspace number 9
bindcode $mod+Shift+19 move container to workspace number 10

# focus / move with arrows
bindsym $mod+Left focus left
bindsym $mod+Right focus right
bindsym $mod+Up focus up
bindsym $mod+Down focus down
bindsym $mod+Shift+Left move left
bindsym $mod+Shift+Right move right
bindsym $mod+Shift+Up move up
bindsym $mod+Shift+Down move down

# ---- RESIZE MODE (SUPER + R) ----
mode "resize" {
    bindsym Left resize shrink width 25 px
    bindsym Right resize grow width 25 px
    bindsym Up resize shrink height 25 px
    bindsym Down resize grow height 25 px
    bindsym Escape mode "default"
    bindsym $mod+r mode "default"
}
bindsym $mod+r mode "resize"

# ---- MEDIA KEYS ----
bindsym XF86AudioRaiseVolume exec --no-startup-id wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+
bindsym XF86AudioLowerVolume exec --no-startup-id wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-
bindsym XF86AudioMute exec --no-startup-id wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
bindsym XF86AudioMicMute exec --no-startup-id wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle
bindsym XF86MonBrightnessUp exec --no-startup-id brightnessctl -e4 -n2 set 5%+
bindsym XF86MonBrightnessDown exec --no-startup-id brightnessctl -e4 -n2 set 5%-
bindsym XF86AudioNext exec --no-startup-id playerctl next
bindsym XF86AudioPause exec --no-startup-id playerctl play-pause
bindsym XF86AudioPlay exec --no-startup-id playerctl play-pause
bindsym XF86AudioPrev exec --no-startup-id playerctl previous

# ---- BAR (replaces waybar) ----
bar {
    status_command i3status -c ~/.config/x11-gaming/i3status.conf
    position top
    tray_output primary
    colors {
        background #1a1a1a
        statusline #dddddd
        separator  #595959
        #                  border  bg      text
        focused_workspace  #ff99ff #ff99ff #1a1a1a
        active_workspace   #595959 #333333 #ffffff
        inactive_workspace #1a1a1a #1a1a1a #888888
        urgent_workspace   #ff5555 #ff5555 #1a1a1a
    }
}
EOF

# --- i3status ---------------------------------------------------------------------
cat >"$CFG_DIR/i3status.conf" <<'EOF'
general {
    colors = true
    color_good = "#ff99ff"
    color_degraded = "#ffcc66"
    color_bad = "#ff5555"
    interval = 5
}
order += "cpu_usage"
order += "memory"
order += "volume master"
order += "tztime local"
cpu_usage     { format = "CPU %usage" }
memory        { format = "RAM %used" threshold_degraded = "10%" }
volume master { format = "VOL %volume" format_muted = "MUTE" device = "default" }
tztime local  { format = "%a %d %b  %H:%M" }
EOF

# --- picom (opacity / blur / shadow / rounding from decoration{}) ---------------
cat >"$CFG_DIR/picom.conf" <<'EOF'
backend = "glx";
vsync = true;
use-damage = true;
unredir-if-possible = true;      # fullscreen games bypass the compositor

corner-radius = 2;               # rounding = 2
rounded-corners-exclude = [ "window_type = 'dock'" ];

active-opacity = 1.0;            # active_opacity
inactive-opacity = 0.7;          # inactive_opacity
frame-opacity = 1.0;
detect-client-opacity = true;
opacity-rule = [
  "100:fullscreen",
  "100:class_g ^= 'steam_app_'",
  "100:class_g = 'Rofi'"
];

shadow = true;                   # shadow { range = 4, color = 0xee1a1a1a }
shadow-radius = 4;
shadow-opacity = 0.93;
shadow-offset-x = -4;
shadow-offset-y = -4;
shadow-color = "#1a1a1a";
shadow-exclude = [ "window_type = 'dock'", "_GTK_FRAME_EXTENTS@", "class_g = 'i3-frame'" ];

blur-method = "dual_kawase";     # blur { size = 5, passes = 1 }
blur-strength = 3;
blur-background-exclude = [ "window_type = 'desktop'", "_GTK_FRAME_EXTENTS@" ];

fading = true;
fade-in-step = 0.08;
fade-out-step = 0.08;
fade-delta = 5;

mark-wmwin-focused = true;
mark-ovredir-focused = true;
detect-rounded-corners = true;
EOF

# --- dunst (replaces swaync) ----------------------------------------------------
cat >"$CFG_DIR/dunstrc" <<'EOF'
[global]
    follow = mouse
    origin = top-right
    offset = 10x40
    frame_width = 2
    frame_color = "#ff99ff"
    corner_radius = 2
    font = monospace 10
[urgency_low]
    background = "#1a1a1aee"
    foreground = "#aaaaaa"
[urgency_normal]
    background = "#1a1a1aee"
    foreground = "#dddddd"
[urgency_critical]
    background = "#1a1a1aee"
    foreground = "#ffffff"
    frame_color = "#ff5555"
EOF

# --- login hook ------------------------------------------------------------------
cat >"$CFG_DIR/login.sh" <<'EOF'
# Sourced by the login shell. Starts X11 only on tty1 when booted via the
# "X11 Gaming" GRUB entry (kernel param gamingx11=1).
if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ] \
   && [ "$(tty)" = /dev/tty1 ] && grep -qw 'gamingx11=1' /proc/cmdline; then
  startx "$HOME/.config/x11-gaming/xinitrc" -- -keeptty >"$HOME/.local/share/x11-gaming.log" 2>&1
  echo "X11 gaming session ended (log: ~/.local/share/x11-gaming.log)."
  echo "Run 'startx ~/.config/x11-gaming/xinitrc' to restart it, or 'reboot' for Hyprland."
fi
EOF

c_info "Configs written to $CFG_DIR"

# ---------------------------------------------------------------------------
# 4. Hook the login shell
# ---------------------------------------------------------------------------
HOOK_SH='[ -f "$HOME/.config/x11-gaming/login.sh" ] && . "$HOME/.config/x11-gaming/login.sh"'
case "$LOGIN_SHELL" in
  bash)
    target=""
    for f in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do
      [ -f "$f" ] && { target="$f"; break; }
    done
    if [ -z "$target" ]; then
      target="$HOME/.bash_profile"
      printf '[[ -f ~/.bashrc ]] && . ~/.bashrc\n' >"$target"
    fi
    add_block "$target" "$HOOK_SH"; c_info "Login hook added to $target" ;;
  zsh)
    target="${ZDOTDIR:-$HOME}/.zprofile"
    add_block "$target" "$HOOK_SH"; c_info "Login hook added to $target" ;;
  fish)
    mkdir -p "$(dirname "$FISH_HOOK")"
    cat >"$FISH_HOOK" <<'EOF'
# X11 gaming session (see ~/.config/x11-gaming/login.sh)
if status is-login; and test -z "$DISPLAY"; and test (tty) = /dev/tty1; and grep -qw 'gamingx11=1' /proc/cmdline
    startx $HOME/.config/x11-gaming/xinitrc -- -keeptty >$HOME/.local/share/x11-gaming.log 2>&1
    echo "X11 gaming session ended. 'reboot' to go back to Hyprland."
end
EOF
    c_info "Login hook added to $FISH_HOOK" ;;
  *)
    c_warn "Unknown login shell '$LOGIN_SHELL'. Add this to its login profile manually:"
    echo "    $HOOK_SH" ;;
esac

# ---------------------------------------------------------------------------
# 5. tty1 autologin - ONLY when booted with gamingx11=1
# ---------------------------------------------------------------------------
if [ "$AUTOLOGIN" -eq 1 ]; then
  existing=$(grep -ls -- '--autologin' "$GETTY_DROPIN_DIR"/*.conf 2>/dev/null | grep -v x11-gaming || true)
  if [ -n "$existing" ]; then
    c_warn "tty1 already autologins ($existing) - not adding another autologin."
  else
    sed "s/@USER@/$USER_NAME/" <<'EOF' | sudo_write "$GETTY_WRAPPER" 755
#!/bin/sh
# getty wrapper for tty1: autologin only when booted with gamingx11=1,
# otherwise identical to the stock Arch getty@.service.
term="${2:-linux}"
if grep -qw 'gamingx11=1' /proc/cmdline; then
  exec /sbin/agetty -o '-p -f -- \u' --noreset --noclear --autologin @USER@ - "$term"
fi
exec /sbin/agetty -o '-- \u' --noreset --noclear - "$term"
EOF
    sudo_write "$GETTY_DROPIN" 644 <<EOF
[Service]
ExecStart=
ExecStart=-$GETTY_WRAPPER %I \$TERM
EOF
    sudo systemctl daemon-reload
    c_info "Conditional autologin on tty1 installed"
  fi
fi

# ---------------------------------------------------------------------------
# 6. GRUB entry (one per installed kernel, regenerated on every grub-mkconfig)
# ---------------------------------------------------------------------------
if [ "$DO_GRUB" -eq 1 ]; then
  command -v grub-mkconfig >/dev/null || die "grub-mkconfig not found (use --no-grub)."
  sudo_write "$GRUB_SCRIPT" 755 <<'EOF'
#!/bin/sh
# Generates "Arch Linux - X11 Gaming (i3)" entries. Installed by install-x11-gaming.sh
set -e
prefix="/usr"
exec_prefix="/usr"
datarootdir="/usr/share"
pkgdatadir="${pkgdatadir:-/usr/share/grub}"
. "$pkgdatadir/grub-mkconfig_lib"

GAMING_PARAMS="systemd.unit=multi-user.target gamingx11=1"
# make sure a display manager never grabs the session on this entry
dm=$(readlink /etc/systemd/system/display-manager.service 2>/dev/null || true)
[ -n "$dm" ] && GAMING_PARAMS="$GAMING_PARAMS systemd.mask=$(basename "$dm")"

if [ "x${GRUB_DEVICE_UUID}" = "x" ] || [ "x${GRUB_DISABLE_LINUX_UUID}" = "xtrue" ] \
   || ! test -e "/dev/disk/by-uuid/${GRUB_DEVICE_UUID}"; then
  LINUX_ROOT_DEVICE="${GRUB_DEVICE}"
else
  LINUX_ROOT_DEVICE="UUID=${GRUB_DEVICE_UUID}"
fi

if [ "x${GRUB_FS}" = "xbtrfs" ]; then
  rootsubvol="$(make_system_path_relative_to_its_root /)"
  rootsubvol="${rootsubvol#/}"
  [ -n "$rootsubvol" ] && GRUB_CMDLINE_LINUX="rootflags=subvol=${rootsubvol} ${GRUB_CMDLINE_LINUX}"
fi

for kernel in /boot/vmlinuz-*; do
  [ -f "$kernel" ] || continue
  name="${kernel#/boot/vmlinuz-}"
  initrd=""
  for img in intel-ucode.img amd-ucode.img "initramfs-${name}.img"; do
    [ -f "/boot/$img" ] && initrd="$initrd $(make_system_path_relative_to_its_root "/boot/$img")"
  done
  echo "Found X11 gaming entry: $name" >&2
  echo "menuentry 'Arch Linux - X11 Gaming (i3, ${name})' --class arch --class gnu-linux --class os {"
  echo "	insmod gzio"
  prepare_grub_to_access_device "${GRUB_DEVICE_BOOT}" | sed 's/^/	/'
  echo "	echo 'Loading ${name} (X11 gaming)...'"
  echo "	linux $(make_system_path_relative_to_its_root "$kernel") root=${LINUX_ROOT_DEVICE} rw ${GRUB_CMDLINE_LINUX} ${GRUB_CMDLINE_LINUX_DEFAULT} ${GAMING_PARAMS}"
  [ -n "$initrd" ] && echo "	initrd${initrd}"
  echo "}"
done
EOF
  [ -d "$(dirname "$GRUB_CFG")" ] || die "$GRUB_CFG not found - set GRUB_CFG=/path/to/grub.cfg"
  c_info "Regenerating $GRUB_CFG"
  sudo grub-mkconfig -o "$GRUB_CFG"
  if sudo grep -q "X11 Gaming" "$GRUB_CFG"; then
    c_info "GRUB entry added."
  else
    c_warn "GRUB entry not found in $GRUB_CFG - check the grub-mkconfig output above."
  fi
fi

echo
c_info "All set. Reboot and pick 'Arch Linux - X11 Gaming (i3, ...)' in GRUB."
c_info "SUPER+Shift+E = reboot back to Hyprland, SUPER+P = toggle compositor."
[ "$AUTOLOGIN" -eq 0 ] && c_info "Log in on tty1 and X11 starts automatically."
