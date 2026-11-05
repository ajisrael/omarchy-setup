#!/bin/bash
# Rebuild the MacBookPro12,1-patched Omarchy kernel (linux-omarchy) and install it.
#
# Run as your normal user (sudo is used for pacman -U). Safe to re-run; use it
# every time the omarchy kernel version bumps (watch
# `pacman -Qu linux-omarchy` / `omarchy update` output).
#
# Unlike the stock-linux loop (rebuild-patch.sh), this builds from
# omacom-io/omarchy-pkgs. The upstream recipe also builds
# linux-omarchy-nvidia-open; it is dropped from the local split package (this
# Mac has no NVIDIA GPU), so only the kernel and its headers are built and
# installed.
#
# See docs/omarchy-4.5.0-upgrade-plan.md and
# docs/macbookpro12-1-keyboard-kernel-patch.md for the full story.

set -euo pipefail
cd "$(dirname "$0")"

PATCHES=(
  0001-spi-pxa2xx-macbookpro12-1-pio.patch
  0002-spi-pxa2xx-lpss-s3-resume.patch
)
REPO=https://github.com/omacom-io/omarchy-pkgs.git
PKGDIR=linux-omarchy
SRCDEST="$PWD/srcdest"
export SRCDEST

mkdir -p "$SRCDEST"

if [[ ! -d omarchy-pkgs/.git ]]; then
  git clone --depth 1 "$REPO" omarchy-pkgs
else
  git -C omarchy-pkgs fetch --depth 1 origin HEAD
  git -C omarchy-pkgs reset --hard FETCH_HEAD
fi

# Fresh copy each run: hand edits are never carried over, and makepkg leftovers
# from a previous version cannot confuse the explicit install below.
rm -rf "$PKGDIR"
cp -r omarchy-pkgs/pkgbuilds/"$PKGDIR" "$PKGDIR"

# Copy every patch, then insert them in reverse so the resulting source=()
# order matches PATCHES (each `sed /^source=(/a` insert lands on top).
for patch in "${PATCHES[@]}"; do
  cp "$patch" "$PKGDIR"/
done
for ((i = ${#PATCHES[@]} - 1; i >= 0; i--)); do
  patch=${PATCHES[$i]}
  grep -q "$patch" "$PKGDIR/PKGBUILD" ||
    sed -i "/^source=(/a\\  \"$patch\"" "$PKGDIR/PKGBUILD"
done
# 2 -> 2.1, which marks the package as locally built. The stable repo ships
# pkgrel=1, so installing 2.1 is a normal upgrade.
sed -i -E 's/^pkgrel=([0-9]+)$/pkgrel=\1.1/' "$PKGDIR/PKGBUILD"

# This Mac has no NVIDIA GPU. Drop linux-omarchy-nvidia-open from the split
# package so makepkg neither packages it nor makes `-s` install its
# nvidia-utils runtime dependency. build() still compiles the modules against
# the tree (an unavoidable part of the recipe), but nothing is installed.
sed -i '/"\$pkgbase-nvidia-open"/d' "$PKGDIR/PKGBUILD"

cd "$PKGDIR"
updpkgsums

# Import the signing keys the PKGBUILD declares in validpgpkeys= - without
# these makepkg dies with "One or more PGP signatures could not be verified!".
# The omarchy patch-set signatures are covered by the same three keys.
for key in $(sed -n '/^validpgpkeys=(/,/^)/p' PKGBUILD | grep -oE '[0-9A-F]{40}'); do
  if gpg --list-keys "$key" >/dev/null 2>&1; then
    continue
  fi
  echo "Importing PGP key $key (declared in validpgpkeys) ..."
  for server in keyserver.ubuntu.com hkps://keys.openpgp.org; do
    gpg --keyserver "$server" --recv-keys "$key" && break
  done
done

echo "Building $(sed -n 's/^pkgver=//p' PKGBUILD)-$(sed -n 's/^pkgrel=//p' PKGBUILD)"

# Drop packages from the previous run so the install cannot see two versions.
rm -f linux-omarchy-*.pkg.tar.zst

# The nvidia-open package was removed from pkgname above, so this produces
# exactly linux-omarchy and linux-omarchy-headers.
MAKEFLAGS="${MAKEFLAGS:--j$(nproc)}" makepkg -s

sudo pacman -U \
  linux-omarchy-[0-9]*.pkg.tar.zst \
  linux-omarchy-headers-[0-9]*.pkg.tar.zst

# The pacman hooks usually rebuild the UKI, but do it explicitly so a hook that
# skipped a failed build cannot leave the old image in place.
sudo limine-mkinitcpio linux-omarchy

echo
echo "Installed the patched Omarchy kernel. Reboot, then verify:"
echo "  uname -r"
echo "  journalctl -k -b | grep -Ei 'disabling DMA|applespi'"
