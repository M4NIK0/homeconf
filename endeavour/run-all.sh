#!/usr/bin/env bash
# Runs steps 1-5 in order. It stops where a reboot or new login is needed:
# run ./run-all.sh again afterwards and it continues from there.
#   ./run-all.sh --restart    start over from step 1
source "$(dirname "$0")/lib.sh"
STATE_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/vr-setup
STATE=$STATE_DIR/progress
BOOT=$(cat /proc/sys/kernel/random/boot_id)
mkdir -p "$STATE_DIR"

case "${1:-}" in
    --restart) rm -f "$STATE" ;;
    "") ;;
    *) die "Usage: ./run-all.sh [--restart]" ;;
esac

# Progress = next stage + the boot in which it was saved
stage=1 saved_boot=
if [ -s "$STATE" ]; then read -r stage saved_boot < "$STATE"; fi
save() { stage=$1; echo "$1 $BOOT" > "$STATE"; }
run()  { say "Running $1"; "$HERE/$1" || die "$1 failed. Fix the problem above, then run ./run-all.sh again."; }
reboot_now() {
    local a
    warn "$1 After rebooting, run ./run-all.sh again."
    read -rp "    Reboot now? Save your work first. [y/N] " a
    if [[ $a == [yY] ]]; then systemctl reboot; fi
    exit 0
}

if [ "$stage" = 1 ]; then
    run 01-system.sh
    save 2
    reboot_now "The new driver needs a reboot."
fi

if [ "$stage" = 2 ]; then
    if [ "$saved_boot" = "$BOOT" ]; then reboot_now "You have not rebooted since step 1."; fi
    run 02-vr-apps.sh
    save 3
fi

if [ "$stage" = 3 ]; then
    run 03-user-config.sh
    save 4
fi

if [ "$stage" = 4 ]; then
    if [ "${PRESSURE_VESSEL_IMPORT_OPENXR_1_RUNTIMES:-}" != 1 ]; then
        reboot_now "Steam needs a fresh login to pick up the VR settings (a reboot is the surest way)."
    fi
    run 04-steam.sh
    save 5
fi

if [ "$stage" = 5 ]; then
    run 04b-base-stations.sh
    save 6
fi

run 05-check.sh
say "Setup finished. See 'Play' in README.md. Re-check any time with ./05-check.sh"
