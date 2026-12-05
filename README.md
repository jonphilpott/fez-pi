# FEZ for Raspberry Pi

A disk image that boots a Raspberry Pi 3, 4 or 5 straight into [FEZ](https://github.com/jonphilpott/fez), the Forth-programmable
virtual analog synth. Write it to an SD card or a USB drive, power on, play. Patches and recordings go in `FEZ/` on a FAT32
partition the card makes for itself on first start, so any computer can read them.

**Status: untested.** Built but not yet booted on any board. Pi 3B first, then the rest.

## Build

Needs Docker (Colima works) and about 40 GB of disk. The first build takes hours (toolchain and kernel, twice).

    ./build.sh                      # both targets, then out/fez-pi.img (256 MB)
    FEZ_TARGET=rpi4 ./build.sh      # one target only: Pi 3 and 4 -> out/rpi4/ (rpi5: Pi 5)

It builds FEZ's latest GitHub release. `FEZ_VERSION=v0.5.20 ./build.sh` picks another; `FEZ_SRC=~/git/fez ./build.sh` builds
your own checkout (uncommitted edits included). `FEZ_PI_VOLUME=fez-os-build` reuses the Docker volume of the old in-repo build.

## How it works

Buildroot builds two kernels (Raspberry Pi's fork) with the whole system inside each, as an initramfs, so the root runs from RAM
and pulling the power cannot corrupt it. One FAT32 partition, `FEZBOOT`, holds both (`kernel8.img` for the Pi 3 and 4,
`kernel_2712.img` for the Pi 5), the firmware, `config.txt` and `cmdline.txt`. `board/fez/overlay/usr/bin/fez-boot` finds or makes
the `FEZ` data partition, picks a sound card (USB first, then the Pi's jack, then the first that opens), and starts X with FEZ.
FEZ runs on core 3, which the kernel keeps free (`isolcpus=3`).

- DSI screens: `display_auto_detect=1` finds the official Raspberry Pi displays; a third-party panel needs its own `dtoverlay=`
  line in `config.txt` on the `FEZBOOT` partition.
- USB boot: Pi 3B needs the USB boot bit set once; Pi 3B+, 4 and 5 boot USB out of the box (Pi 4: recent EEPROM).

## Licences

FEZ is MIT (`LICENSE`). The image also holds GPL and similar free software, and Broadcom's firmware under `LICENCE.broadcom`.
`SOURCE.txt` says where the source is.

`tools/release.sh` makes a release of FEZ's latest release, under the same version number. Each one carries a small `FEZ-pi-build` source file; the full `FEZ-pi-source`
archive (over 1 GB) is made and uploaded only when Buildroot or a third-party source changes, and otherwise the release notes
link to the last one. `tools/full-source.txt` records what that one holds.

The PC (x86_64) live USB image is still built in the FEZ repository's `os/` folder.
