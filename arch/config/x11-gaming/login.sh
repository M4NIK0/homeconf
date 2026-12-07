# Sourced by the login shell. Starts X11 only on tty1 when booted via the
# "X11 Gaming" GRUB entry (kernel param gamingx11=1).
if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ] \
   && [ "$(tty)" = /dev/tty1 ] && grep -qw 'gamingx11=1' /proc/cmdline; then
  startx "$HOME/.config/x11-gaming/xinitrc" -- -keeptty >"$HOME/.local/share/x11-gaming.log" 2>&1
  echo "X11 gaming session ended (log: ~/.local/share/x11-gaming.log)."
  echo "Run 'startx ~/.config/x11-gaming/xinitrc' to restart it, or 'reboot' for Hyprland."
fi
