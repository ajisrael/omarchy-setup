#!/bin/bash
# Stage the local kernel patches for building on this machine.
#
# Copies the patches and the matching rebuild script from this repo's build/
# into a dedicated directory on this system, where the rebuild script will
# clone the packaging tree next to them. Safe to re-run; takes an optional
# destination directory.
#
#   ./build/setup-patch.sh              # stock Arch linux -> ~/build/linux/
#   ./build/setup-patch.sh --omarchy    # linux-omarchy    -> ~/build/linux-omarchy/
#
# Run once after cloning this repo, and again after pulling in newer patch
# versions. The stock variant is the fallback kernel; the omarchy variant is
# the one this box boots after the 4.5.0 migration.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

MODE=stock
if [[ ${1:-} == "--omarchy" ]]; then
  MODE=omarchy
  shift
fi

PATCHES=(
  0001-spi-pxa2xx-macbookpro12-1-pio.patch
  0002-spi-pxa2xx-lpss-s3-resume.patch
)

if [[ $MODE == omarchy ]]; then
  DEST="${1:-$HOME/build/linux-omarchy}"
  BUILDER=rebuild-omarchy-patch.sh
else
  DEST="${1:-$HOME/build/linux}"
  BUILDER=rebuild-patch.sh
fi

FILES=("$BUILDER" "${PATCHES[@]}")

mkdir -p "$DEST"
# Drop the old rebuild.sh name if an earlier run staged it before the
# rename - nothing else in $DEST is touched (the packaging tree stays).
rm -f "$DEST/rebuild.sh"
for f in "${FILES[@]}"; do
  cp "$SCRIPT_DIR/$f" "$DEST/"
done
chmod +x "$DEST/$BUILDER"

echo "Staged ${#FILES[@]} $MODE build files in $DEST"
echo "Rebuild the patched kernel with: $DEST/$BUILDER"
