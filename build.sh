#!/bin/bash
# Builds the Pi image from FEZ's latest GitHub release. Needs Docker (Colima works); hours the first time (the toolchain and
# kernel), minutes after.
#   ./build.sh                     both targets, then out/fez-pi.img
#   FEZ_TARGET=rpi4 ./build.sh     the Raspberry Pi 3 and 4 kernel and system   -> out/rpi4/
#   FEZ_TARGET=rpi5 ./build.sh     the Raspberry Pi 5 kernel and system         -> out/rpi5/
#   FEZ_VERSION=v0.5.20            build that release instead of the latest
#   FEZ_SRC=~/git/fez              build that FEZ checkout (uncommitted edits included) instead of a release
#   FEZ_PI_VOLUME=name             the Docker volume that holds the build (default fez-pi-build; fez-os-build reuses the old tree)
# The build lives in a Docker volume, not in the repository: Buildroot needs Linux and tens of gigabytes.
set -e
cd "$(dirname "$0")"
# GitHub redirects .../releases/latest to .../releases/tag/vX.Y.Z, so the last part of the final address is the newest release.
if [ -z "$FEZ_SRC$FEZ_VERSION" ]; then
  url=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/jonphilpott/fez/releases/latest)
  FEZ_VERSION=${url##*/}
  case $FEZ_VERSION in v[0-9]*) ;; *) echo "cannot find FEZ's latest release (got $url)" >&2; exit 1 ;; esac
fi
export FEZ_VERSION                       # so that both targets below get the same release, even if a new one appears meanwhile
if [ -z "$FEZ_TARGET" ]; then
  for t in rpi4 rpi5; do FEZ_TARGET=$t ./build.sh "$@"; done
  exec ./make-image.sh
fi
echo "FEZ: building ${FEZ_SRC:-$FEZ_VERSION} for $FEZ_TARGET"
VOL=${FEZ_PI_VOLUME:-fez-pi-build}
docker build -q -t fez-pi-build . > /dev/null
LOCAL=
if [ -n "$FEZ_SRC" ]; then
  LOCAL=1
  # Copy the checkout (what git knows about, uncommitted edits included, build products left out) into the volume.
  ( cd "$FEZ_SRC" && git ls-files -z -co --exclude-standard | while IFS= read -r -d '' f; do [ -e "$f" ] && printf '%s\0' "$f"; done \
    | COPYFILE_DISABLE=1 tar --no-xattrs --null -T - -cf - ) \
    | docker run --rm -i -v "$VOL":/build fez-pi-build sh -c 'rm -rf /build/fez-src && mkdir /build/fez-src && tar -xf - -C /build/fez-src'
fi
docker run --rm -t -e FEZ_TARGET -e FEZ_VERSION -e FEZ_LOCAL=$LOCAL -v "$VOL":/build -v "$PWD":/fez-pi:ro fez-pi-build /fez-pi/in-container.sh "$@"
rm -rf out/$FEZ_TARGET; mkdir -p out/$FEZ_TARGET
docker run --rm -v "$VOL":/build fez-pi-build tar -C /build/out-$FEZ_TARGET/images/bootfiles -cf - . | tar -C out/$FEZ_TARGET -xf -
echo "${FEZ_SRC:-$FEZ_VERSION}" > out/$FEZ_TARGET/FEZ_VERSION     # which FEZ is inside; tools/release.sh reads it
ls -l out/$FEZ_TARGET
