# Shared helpers, sourced by the numbered scripts.
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$HERE/config.env"
say()  { printf '\n\e[1;36m==> %s\e[0m\n' "$*"; }
warn() { printf '\e[1;33m[!] %s\e[0m\n' "$*"; }
die()  { printf '\e[1;31m[x] %s\e[0m\n' "$*" >&2; exit 1; }
# vendor:device of the NVIDIA GPU, e.g. 10de:2860
nvidia_id() {
    local d
    for d in /sys/bus/pci/devices/*; do
        [[ $(<"$d/vendor") == 0x10de && $(<"$d/class") == 0x03* ]] || continue
        printf '10de:%s\n' "$(sed 's/^0x//' "$d/device")"; return 0
    done
    return 1
}
# True if the running Steam client was started with the NVIDIA GPU selected
steam_on_nvidia() {
    local p; p=$(pgrep -x steam | head -1) && [ -n "$p" ] \
        && tr '\0' '\n' < "/proc/$p/environ" | grep -qx "MESA_VK_DEVICE_SELECT=$(nvidia_id)"
}
[ "$EUID" -ne 0 ] || die "Run as your normal user, not root (sudo is called when needed)."
