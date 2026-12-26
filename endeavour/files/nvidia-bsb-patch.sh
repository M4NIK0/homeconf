#!/usr/bin/env bash
# Applies the Bigscreen Beyond DSC fix to the NVIDIA DKMS source before DKMS builds it.
# If the patch no longer fits a new driver, the source is left untouched: the driver
# still builds and works, only the fix is missing.
patch_file=${1:-/usr/local/share/nvidia-bsb/dsc-fix.patch}
root=${2:-/usr/src}
for src in "$root"/nvidia-*/; do
    [ -f "$src/src/common/modeset/timing/nvt_dsc_pps.c" ] || continue
    if grep -q 'VESA DSC 1.1' "$src/src/common/modeset/timing/nvt_dsc_pps.c"; then
        echo "Beyond DSC fix already in $src"
    elif patch -d "$src" -p1 -N --dry-run < "$patch_file" >/dev/null; then
        patch -d "$src" -p1 -N --no-backup-if-mismatch < "$patch_file"
    else
        echo "WARNING: Beyond DSC fix does not apply to $src - building UNPATCHED driver" >&2
    fi
done
exit 0
