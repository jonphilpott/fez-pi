#!/bin/bash
# Makes out/fez-pi.img and out/fez-pi-tablet.img from the two Pi builds: the disk image for an SD card (write it with Raspberry Pi Imager's "use custom",
# Etcher or dd). Needs FEZ_TARGET=rpi4 ./build.sh and FEZ_TARGET=rpi5 ./build.sh to have run first (they fill out/rpi4 and rpi5).
#   ./make-image.sh [SIZE_MB]      (default 256; the card must be at least that big, and any bigger one is fine)
# The image holds one FAT32 partition, labelled FEZBOOT, which is what a Pi's firmware reads at power on:
#   kernel8.img        the Pi 3 and 4 kernel and the whole system (an initramfs); kernel_2712.img the same for the Pi 5
#   *.dtb, overlays/   the device trees (a description of each board) and the add-on hardware descriptions (DSI screens)
#   start*.elf, fixup*.dat, bootcode.bin   the firmware's own files (a Pi 3 and a Pi 4 use different ones)
#   config.txt, cmdline.txt   plain text: boot settings and the kernel's command line (board/fez-pi/)
#   SOURCE.txt         where the source code of everything in the image is
# The tablet image is the same, except that its cmdline.txt also says fez.tablet, which makes fez-client start FEZ with
# --tablet (the handheld UI with a touch deck below it), for a Pi with a touchscreen.
# On its first start the card adds a second partition, labelled FEZ, in all the free space after it, for patches and recordings
# (fez-boot does this, as on the PC stick). Any computer can read both partitions.
set -e
cd "$(dirname "$0")"
SIZE=${1:-256}
for t in rpi4 rpi5; do [ -f out/$t/Image ] || { echo "out/$t/Image is missing: run FEZ_TARGET=$t ./build.sh first" >&2; exit 1; }; done
if ! docker image inspect fez-os-pi-image > /dev/null 2>&1; then
  docker build -q -t fez-os-pi-image - > /dev/null <<'DOCKERFILE'
FROM ubuntu:24.04
RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends dosfstools mtools fdisk
DOCKERFILE
fi
# The tablet's cmdline.txt: the normal one with fez.tablet added to its single line.
mkdir -p out/cfg-tablet
{ tr -d '\n' < board/fez-pi/cmdline.txt; echo " fez.tablet"; } > out/cfg-tablet/cmdline.txt
for VARIANT in "" -tablet; do
docker run --rm -e MB="$SIZE" -e VARIANT="$VARIANT" -v "$PWD/out":/out -v "$PWD/board/fez-pi":/cfg:ro -v "$PWD/out/cfg-tablet":/cfgt:ro -v "$PWD/SOURCE.txt":/SOURCE.txt:ro fez-os-pi-image sh -c '
  set -e
  IMG=/out/fez-pi$VARIANT.img; OFF=1048576
  rm -f $IMG; truncate -s ${MB}M $IMG
  # an MBR partition table, one FAT32 partition (type c) from sector 2048: the Pi firmware reads exactly this
  echo "start=2048, type=c, bootable" | sfdisk -q $IMG
  mformat -i $IMG@@$OFF -F -v FEZBOOT -T $(( (MB * 2048) - 2048 )) ::
  put() { mcopy -i $IMG@@$OFF "$@"; }
  put /out/rpi4/Image ::/kernel8.img                 # the Pi 3 and 4 kernel (64-bit)
  put /out/rpi5/Image ::/kernel_2712.img             # the Pi 5 kernel
  put /out/rpi4/*.dtb /out/rpi5/*.dtb ::/            # every board'"'"'s device tree (the two sets do not overlap)
  put /out/rpi4/bootcode.bin /out/rpi4/start*.elf /out/rpi4/fixup*.dat ::/
  mmd -i $IMG@@$OFF ::/overlays
  put /out/rpi4/overlays/* ::/overlays/
  CMD=/cfg/cmdline.txt; [ -n "$VARIANT" ] && CMD=/cfgt/cmdline.txt
  put /cfg/config.txt /SOURCE.txt /out/rpi4/LICENCE.broadcom ::/
  put $CMD ::/cmdline.txt
  mdir -i $IMG@@$OFF ::/
'
done
rm -rf out/cfg-tablet
ls -l out/fez-pi.img out/fez-pi-tablet.img
