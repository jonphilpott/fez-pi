#!/bin/bash
# Makes a release of the Raspberry Pi image: builds both targets, writes the image, zips it, makes the source files
# (tools/source-archive.sh: the full source archive only when third-party sources changed), and (after you say yes) tags and
# publishes it on GitHub. NOT YET RUN from start to finish.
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
tools/source-archive.sh "$V"
FULL=$(cat dist/source-$TAG.full)
FILES=(dist/FEZ-pi-v$V.zip dist/FEZ-pi-build-$TAG.tar.gz)
FULLNAME=FEZ-pi-source-$FULL.tar.gz
if [ "$FULL" = "$TAG" ]; then
  FILES+=(dist/$FULLNAME)
else                                        # an earlier archive is relied on, so it must still be there
  gh release view "$FULL" --json assets --jq '.assets[].name' | grep -qxF "$FULLNAME" ||
    { echo "$FULLNAME is missing from release $FULL: run again with FEZ_PI_FULL=1" >&2; exit 1; }
fi
REPO=$(gh repo view --json url --jq .url)
NOTES="FEZ $FEZV on a Raspberry Pi 3, 4 or 5. Write the .img inside the zip to an SD card or USB drive.

Source code: FEZ-pi-build-$TAG.tar.gz (FEZ and the build settings) in this release, and for the other free software in the image [$FULLNAME]($REPO/releases/download/$FULL/$FULLNAME)."
ls -l "${FILES[@]}"
printf "Publish %s (FEZ %s inside)? [y/N] " "$TAG" "$FEZV"; read -r ans; [ "$ans" = y ] || exit 1
if [ "$FULL" = "$TAG" ]; then               # remember what this full archive holds, for the next release
  { echo "$TAG"; cat dist/source-$TAG.sums; } > tools/full-source.txt
  git add tools/full-source.txt
  git diff --cached --quiet || git commit -q -m "Record the full source archive of $TAG"
fi
git tag "$TAG"; git push -q origin main "$TAG"
gh release create "$TAG" --title "FEZ for Raspberry Pi $V" --notes "$NOTES" "${FILES[@]}"
