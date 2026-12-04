#!/bin/bash
# Makes a release of the Raspberry Pi image: builds both targets, writes the image, zips it, and (after you say yes) tags and
# publishes it on GitHub. NOT YET RUN: the first release is the test of this script.
#   tools/release.sh VERSION [FEZ_VERSION_NOTE]     e.g.  tools/release.sh 0.1.0
# The FEZ inside is its latest GitHub release; set FEZ_VERSION=vX.Y.Z to release an image with another one.
set -e -o pipefail
cd "$(dirname "$0")/.."
V=${1:?usage: tools/release.sh VERSION}; TAG=v$V
[ -z "$(git status --porcelain)" ] || { echo "commit your changes first"; exit 1; }
unset FEZ_SRC FEZ_TARGET                    # a release is both targets, from a published FEZ
mkdir -p dist
./build.sh > dist/build.log 2>&1
FEZV=$(cat out/rpi4/FEZ_VERSION)
cp out/fez-pi.img dist/FEZ-pi-v$V.img
(cd dist && rm -f FEZ-pi-v$V.zip && zip -q FEZ-pi-v$V.zip FEZ-pi-v$V.img) && rm dist/FEZ-pi-v$V.img
ls -l dist/FEZ-pi-v$V.zip
printf "Publish %s (FEZ %s inside)? [y/N] " "$TAG" "$FEZV"; read -r ans; [ "$ans" = y ] || exit 1
git tag "$TAG"; git push -q origin main "$TAG"
gh release create "$TAG" --title "FEZ for Raspberry Pi $V" --notes "FEZ $FEZV on a Raspberry Pi 3, 4 or 5. Write the .img inside the zip to an SD card or USB drive." dist/FEZ-pi-v$V.zip
