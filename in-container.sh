#!/bin/sh
# Runs inside the build container (started by build.sh). Configures Buildroot with this tree and builds one Pi target:
# FEZ_TARGET=rpi4 (Raspberry Pi 3 and 4) or rpi5 (Raspberry Pi 5). Then gathers what the SD card's boot partition needs.
set -e
BR_VERSION=2026.02.3
BR=/build/buildroot-$BR_VERSION
TARGET=${FEZ_TARGET:?set FEZ_TARGET to rpi4 or rpi5}
case "$TARGET" in rpi4|rpi5) ;; *) echo "unknown FEZ_TARGET $TARGET" >&2; exit 1 ;; esac
OUT=/build/out-$TARGET
# the first run fetches Buildroot itself (pinned); later runs, and a volume that already has it, skip this
if [ ! -d "$BR" ]; then
  wget -q -O /build/buildroot.tar.xz https://buildroot.org/downloads/buildroot-$BR_VERSION.tar.xz
  tar -C /build -xf /build/buildroot.tar.xz
fi
make -C "$BR" O="$OUT" BR2_EXTERNAL=/fez-pi fez_${TARGET}_defconfig
# FEZ_SRCDIR is set only when build.sh was given a local checkout (FEZ_SRC); otherwise the release build.sh chose is downloaded.
# A value on make's command line replaces the one written in package/fez/fez.mk.
if [ -n "$FEZ_LOCAL" ]; then FEZARG=FEZ_SRCDIR=/build/fez-src; else FEZARG=${FEZ_VERSION:+FEZ_VERSION=$FEZ_VERSION}; fi
make -C "$OUT" $FEZARG fez-dirclean
make -C "$OUT" $FEZARG "$@"

# The firmware package installs only the files of one Pi variant, so take them all from its build folder: a Pi 3 starts with
# start.elf and a Pi 4 with start4.elf. Overlays are the small files that describe add-on hardware (DSI screens among them).
B=$OUT/images/bootfiles
rm -rf "$B"; mkdir -p "$B"
cp "$OUT/images/Image" "$B/Image"
cp "$OUT"/images/*.dtb "$B/"
FW=$(ls -d "$OUT"/build/rpi-firmware-*/boot | head -1)
cp "$FW"/bootcode.bin "$FW"/start*.elf "$FW"/fixup*.dat "$B/"
cp -r "$FW/overlays" "$B/overlays"
cp "$FW/LICENCE.broadcom" "$B/LICENCE.broadcom"      # the firmware's licence must travel with it
ls -l "$B"
