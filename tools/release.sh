#!/bin/bash
# Makes a release of the Raspberry Pi image: builds both targets, writes the image, zips it, makes the source files
# (tools/source-archive.sh: the full source archive only when third-party sources changed), and (after you say yes) tags and
# publishes it on GitHub.
#   tools/release.sh        the version is FEZ's: its latest GitHub release goes inside, and the image is released as that vX.Y.Z
# Set FEZ_VERSION=vX.Y.Z to release another FEZ release instead.
set -e -o pipefail
cd "$(dirname "$0")/.."
[ $# = 0 ] || { echo "usage: tools/release.sh (no arguments: the version is FEZ's)" >&2; exit 2; }
[ -z "$(git status --porcelain)" ] || { echo "commit your changes first"; exit 1; }
unset FEZ_SRC FEZ_TARGET                    # a release is both targets, from a published FEZ
# GitHub redirects .../releases/latest to .../releases/tag/vX.Y.Z, so the last part of the final address is the newest release.
if [ -z "$FEZ_VERSION" ]; then
  url=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/jonphilpott/fez/releases/latest)
  FEZ_VERSION=${url##*/}
fi
case $FEZ_VERSION in v[0-9]*) ;; *) echo "not a FEZ release: $FEZ_VERSION" >&2; exit 1 ;; esac
export FEZ_VERSION                          # build.sh downloads and builds this one
TAG=$FEZ_VERSION; V=${TAG#v}
echo "FEZ release: $TAG"
if git rev-parse -q --verify "refs/tags/$TAG" > /dev/null || gh release view "$TAG" > /dev/null 2>&1; then
  echo "this repository already has a tag or release $TAG" >&2; exit 1
fi
mkdir -p dist
./build.sh > dist/build.log 2>&1
FEZV=$(cat out/rpi4/FEZ_VERSION)
for N in "" -tablet; do
  cp out/fez-pi$N.img dist/FEZ-pi$N-v$V.img
  (cd dist && rm -f FEZ-pi$N-v$V.zip && zip -q FEZ-pi$N-v$V.zip FEZ-pi$N-v$V.img) && rm dist/FEZ-pi$N-v$V.img
done
tools/source-archive.sh "$V"
FULL=$(cat dist/source-$TAG.full)
FILES=(dist/FEZ-pi-v$V.zip dist/FEZ-pi-tablet-v$V.zip dist/FEZ-pi-build-$TAG.tar.gz)
FULLNAME=FEZ-pi-source-$FULL.tar.gz
if [ "$FULL" = "$TAG" ]; then
  FILES+=(dist/$FULLNAME)
else                                        # an earlier archive is relied on, so it must still be there
  gh release view "$FULL" --json assets --jq '.assets[].name' | grep -qxF "$FULLNAME" ||
    { echo "$FULLNAME is missing from release $FULL: run again with FEZ_PI_FULL=1" >&2; exit 1; }
fi
REPO=$(gh repo view --json url --jq .url)
NOTES="FEZ $FEZV on a Raspberry Pi 3, 4 or 5. Write the .img inside the zip to an SD card or USB drive. FEZ-pi-tablet is the same, but starts FEZ with --tablet (a touch deck under the screens), for a Pi with a touchscreen.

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
