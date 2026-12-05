#!/bin/bash
# Makes the source files for a release, in dist/, from the build that build.sh left in the Docker volume.
#   tools/source-archive.sh VERSION            e.g.  tools/source-archive.sh 0.1.2
# Always: FEZ-pi-build-vVERSION.tar.gz, small: this repository, FEZ's source, the Buildroot configurations and package lists.
# Only when needed: FEZ-pi-source-vVERSION.tar.gz, over 1 GB: the source of everything. It is needed when Buildroot or any
# third-party source, patch or licence text differs from the last full archive, which tools/full-source.txt describes
# (first line: the release that holds it; then a checksum for each file). FEZ_PI_FULL=1 makes it regardless.
# Writes dist/source-vVERSION.full (the release whose full archive covers this build) and dist/source-vVERSION.sums.
set -e -o pipefail
cd "$(dirname "$0")/.."
V=${1:?usage: tools/source-archive.sh VERSION}; TAG=v$V
VOL=${FEZ_PI_VOLUME:-fez-pi-build}
RECORD=tools/full-source.txt
FEZV=$(cat out/rpi4/FEZ_VERSION)
[ "$FEZV" = "$(cat out/rpi5/FEZ_VERSION)" ] || { echo "out/rpi4 and out/rpi5 hold different FEZ versions" >&2; exit 1; }
case $FEZV in v[0-9]*) ;; *) echo "out/ was built from a local checkout ($FEZV), not a FEZ release" >&2; exit 1 ;; esac
mkdir -p dist

in_volume() { docker run --rm -i -e FEZV="$FEZV" -v "$VOL":/build -v "$PWD":/fez-pi:ro fez-pi-build sh -ec "$1"; }

echo "source: collecting legal info (log: dist/legal-info.log)"
in_volume 'for t in rpi4 rpi5; do make -C /build/out-$t BR2_EXTERNAL=/fez-pi FEZ_VERSION=$FEZV legal-info; done' > dist/legal-info.log 2>&1

# One line per third-party file. Left out: FEZ itself (in the small file every time), and the configurations and lists that
# name its version.
in_volume '
  cd /build
  { echo "buildroot $(sha256sum < buildroot.tar.xz | cut -d" " -f1)"
    for t in rpi4 rpi5; do
      grep -vE "  (README|buildroot\.config|(host-)?manifest\.csv|(host-)?(sources|licenses)/fez-.*)$" out-$t/legal-info/legal-info.sha256 | sed "s/^/$t /"
    done; } | LC_ALL=C sort' > dist/source-$TAG.sums

FULL=
if [ -z "$FEZ_PI_FULL" ] && [ -f $RECORD ] && tail -n +2 $RECORD | cmp -s - dist/source-$TAG.sums; then FULL=$(head -1 $RECORD); fi

git archive --format=tar --prefix=fez-pi/ HEAD > dist/fez-pi.tar
# pack NAME KIND: writes the archive to standard output
pack() {
  docker run --rm -e N="$1" -e KIND="$2" -v "$VOL":/build:ro -v "$PWD/dist":/dist:ro fez-pi-build sh -ec '
    S=/tmp/s/$N; mkdir -p $S; cp /dist/fez-pi.tar $S/
    if [ $KIND = full ]; then
      cp /build/buildroot.tar.xz $S/$(cd /build && ls -d buildroot-*/ | head -1 | tr -d /).tar.xz
      echo "Files that legal-info-rpi5 shares with legal-info-rpi4 are stored only in legal-info-rpi4." > $S/README.txt
      for t in rpi4 rpi5; do cp -a /build/out-$t/legal-info $S/legal-info-$t; done
      cd $S/legal-info-rpi5
      find sources host-sources licenses host-licenses -type f | while IFS= read -r f; do
        if cmp -s "$f" "../legal-info-rpi4/$f"; then rm "$f"; fi
      done
    else
      echo "This repository, FEZ'\''s source and the build settings. The source of the other software is in the full" > $S/README.txt
      echo "source archive that this release'\''s notes link to." >> $S/README.txt
      cp -r /build/out-rpi4/legal-info/sources/fez-* $S/
      for t in rpi4 rpi5; do
        mkdir $S/$t; cp /build/out-$t/legal-info/buildroot.config /build/out-$t/legal-info/*manifest.csv $S/$t/
      done
    fi
    tar --hard-dereference -C /tmp/s -czf - $N'
}
pack FEZ-pi-build-$TAG build > dist/FEZ-pi-build-$TAG.tar.gz
rm -f dist/FEZ-pi-source-$TAG.tar.gz
if [ -z "$FULL" ]; then
  echo "source: third-party sources changed (or FEZ_PI_FULL set): making the full archive"
  pack FEZ-pi-source-$TAG full > dist/FEZ-pi-source-$TAG.tar.gz
  FULL=$TAG
else
  echo "source: third-party sources are the same as in $FULL's full archive"
fi
rm dist/fez-pi.tar
echo "$FULL" > dist/source-$TAG.full
