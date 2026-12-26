#!/usr/bin/env bash
# Writes Envision and WayVR settings in your home. No root. Safe to re-run.
source "$(dirname "$0")/lib.sh"
CFG=${XDG_CONFIG_HOME:-$HOME/.config}
APPS=${XDG_DATA_HOME:-$HOME/.local/share}/applications

if pgrep -x envision >/dev/null; then die "Close Envision first: it overwrites its config."; fi
[ -f /usr/share/applications/wayvr.desktop ] || die "WayVR is not installed. Run ./02-vr-apps.sh"

say "Envision plugins: performance power profile while VR runs"
mkdir -p "$APPS"
cp "$HERE"/files/vr-power-{on,off}.desktop "$APPS/"

say "Envision settings"
f=$CFG/envision/envision.json
mkdir -p "${f%/*}"
if [ -s "$f" ]; then cp "$f" "$f.bak-$(date +%s)"; else
    echo '{"selected_profile_uuid":"","debug_view_enabled":false,"user_profiles":[]}' > "$f"
fi
compute=true; [ "$MONADO_REALTIME" = 1 ] || compute=false
jq --argjson scale "$RENDER_SCALE" --argjson compute "$compute" --arg mode "$DISPLAY_MODE" \
   --arg wait "$((DISCOVER_SECONDS * 1000))" --arg ipd "$IPD_MM" --arg apps "$(realpath "$APPS")" '
  .profiles_enabled = false
  | .global_preferences = ((.global_preferences // {}) + {
      xrservice_type: "Monado", ovr_comp: "Xrizer", scale_percentage: $scale,
      use_compositor_gpu_compute: $compute, nvidia_mitigation: true
    })
  | .global_preferences.use_min_frame_period //= false
  | .global_preferences.monado_ui //= false
  | .global_preferences.env_vars = ((.global_preferences.env_vars // {}) + {
      XRT_COMPOSITOR_DESIRED_MODE: $mode,
      XRT_COMPOSITOR_FORCE_WAYLAND_DIRECT: "true",
      U_PACING_COMP_TIME_FRACTION_PERCENT: "90",
      LH_DISCOVER_WAIT_MS: $wait
    } | if $ipd == "" then del(.LH_OVERRIDE_IPD_MM) else .LH_OVERRIDE_IPD_MM = $ipd end)
  | .xr_plugins = ((.xr_plugins // []) + ["/usr/share/applications/wayvr.desktop",
      "\($apps)/vr-power-on.desktop", "\($apps)/vr-power-off.desktop"] | unique)
' "$f" > "$f.new"
mv "$f.new" "$f"
jq '{global_preferences, xr_plugins}' "$f"

say "WayVR: use the config in ./wayvr"
"$HERE/link-wayvr.sh"

say "Let Steam games see Monado"
install -Dm644 "$HERE/files/vr-openxr.conf" "$CFG/environment.d/vr-openxr.conf"

say "Done. LOG OUT and back in, then run ./04-steam.sh"
