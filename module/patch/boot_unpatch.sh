#!/system/bin/sh
#######################################################################################
# APatch Boot Image Unpatcher
# Imported from https://github.com/bmax121/APatch/blob/main/app/src/main/assets/boot_unpatch.sh
#######################################################################################

MODPATH=${0%/*}
ARCH=$(getprop ro.product.cpu.abi)
PNDIR="/data/adb/patchnest"
BACKUP_DIR="$PNDIR/backup"
AUTORECOVERY_MARKER="$PNDIR/autorecovery_active"

# Load utility functions
. "$MODPATH/util_functions.sh"

BOOTIMAGE=$1

# ============================================================
# auto_unpatch()
# Bootloop Auto-Recovery entry point.
# Flashes back the LATEST backup boot image from
# /data/adb/patchnest/backup/ to the active boot slot.
# Leaves the autorecovery_active marker in place until a
# healthy boot clears it (so the WebUI can show the status).
# Returns 0 on success, non-zero on failure.
# ============================================================
auto_unpatch() {
    if [ -z "$BOOTIMAGE" ] || [ ! -e "$BOOTIMAGE" ]; then
        >&2 echo "! auto_unpatch: BOOTIMAGE not set or missing ($BOOTIMAGE)"
        return 1
    fi
    command -v flash_image >/dev/null 2>&1 || return 2
    [ -d "$BACKUP_DIR" ] || return 3

    target_real=$(readlink -f "$BOOTIMAGE" 2>/dev/null || printf '%s' "$BOOTIMAGE")
    target_name=$(basename "$target_real")
    selected_backup=""

    for candidate in $(ls -1t "$BACKUP_DIR"/boot_backup_*.img 2>/dev/null); do
        [ -s "$candidate" ] || continue
        manifest="${candidate%.img}.json"
        [ -f "$manifest" ] || continue

        verified=$(grep -o '"backup_verified"[[:space:]]*:[[:space:]]*[a-z]*' "$manifest" 2>/dev/null \
            | head -n 1 | sed -E 's/.*:[[:space:]]*([a-z]*).*/\1/')
        [ "$verified" = "true" ] || continue

        recorded_name=$(grep -o '"boot_image"[[:space:]]*:[[:space:]]*"[^"]*"' "$manifest" 2>/dev/null \
            | head -n 1 | sed -E 's/.*:[[:space:]]*"([^"]*)".*/\1/')
        [ "$recorded_name" = "$target_name" ] || continue

        recorded_sha=$(grep -o '"backup_sha256"[[:space:]]*:[[:space:]]*"[^"]*"' "$manifest" 2>/dev/null \
            | head -n 1 | sed -E 's/.*:[[:space:]]*"([^"]*)".*/\1/')
        if [ -n "$recorded_sha" ] && [ "$recorded_sha" != "null" ]; then
            actual_sha=$(image_stream_sha256 "$candidate")
            [ "$actual_sha" = "$recorded_sha" ] || continue
        fi

        validate_tmp=$(mktemp -d)
        if (cd "$validate_tmp" && magiskboot unpack "$candidate" >/dev/null 2>&1); then
            selected_backup="$candidate"
            rm -rf "$validate_tmp"
            break
        fi
        rm -rf "$validate_tmp"
    done

    if [ -z "$selected_backup" ]; then
        >&2 echo "! auto_unpatch: no verified backup matches target $target_name"
        return 4
    fi

    echo "- auto_unpatch: verified backup: $selected_backup"
    if ! flash_image "$selected_backup" "$BOOTIMAGE"; then
        >&2 echo "! auto_unpatch: flash/readback verification failed"
        return 5
    fi

    echo "0" > "$PNDIR/boot_count" 2>/dev/null
    echo "- auto_unpatch: flash successful and verified"
    return 0
}

[ -e "$BOOTIMAGE" ] || { echo "- $BOOTIMAGE does not exist!"; exit 1; }

echo "- Target image: $BOOTIMAGE"

  # Check for dependencies
command -v magiskboot >/dev/null 2>&1 || { echo "- Command magiskboot not found!"; exit 1; }
command -v kptools >/dev/null 2>&1 || { echo "- Command kptools not found!"; exit 1; }

# Never reuse artifacts left by an interrupted previous operation.
rm -f kernel kernel.ori new-boot.img

if [ ! -f kernel ]; then
echo "- Unpacking boot image"
magiskboot unpack "$BOOTIMAGE" >/dev/null 2>&1
if [ $? -ne 0 ]; then
    >&2 echo "! Unpack error: $?"
    exit 1
  fi
fi

if [ -n "$(kptools -i kernel -l 2>/dev/null | grep patched=true)" ]; then
  echo "- kernel has been patched"
  mv kernel kernel.ori
  echo "- Unpatching kernel"
  if ! kptools -u --image kernel.ori --out kernel; then
    >&2 echo "! Unpatch error"
    exit 1
  fi
  echo "- Repacking boot image"
  if ! magiskboot repack "$BOOTIMAGE" >/dev/null 2>&1; then
    >&2 echo "! Repack error"
    exit 1
  fi
else
  echo "- no need unpatch"
  exit 0
fi

if [ ! -s "new-boot.img" ]; then
  >&2 echo "! Unpatch repack produced no non-empty new-boot.img"
  exit 1
fi
echo "- Validating unpatched boot image"
validate_tmp=$(mktemp -d)
if ! (cd "$validate_tmp" && magiskboot unpack "$OLDPWD/new-boot.img" >/dev/null 2>&1); then
  rm -rf "$validate_tmp"
  >&2 echo "! Unpatched boot image validation failed"
  exit 1
fi
rm -rf "$validate_tmp"

if [ ! -b "$BOOTIMAGE" ] && [ ! -c "$BOOTIMAGE" ]; then
  >&2 echo "! Refusing to flash non-device target: $BOOTIMAGE"
  save_image_to_storage "new-boot.img"
  exit 1
fi

echo "- Flashing boot image"
flash_image new-boot.img "$BOOTIMAGE"
flash_rc=$?
if [ "$flash_rc" -ne 0 ]; then
  >&2 echo "! Flash or readback verification error: $flash_rc"
  save_image_to_storage "new-boot.img"
  exit 1
fi

echo "- Flash successful and verified"
echo "- Flash successful"

# Reset any error code
true
