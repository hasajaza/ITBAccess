#!/bin/bash
# Makes the archive for players: dist/ITB_Access-<version>.zip
set -e
cd "$(dirname "$0")"

VERSION=$(sed -n 's/^\tversion = "\(.*\)",$/\1/p' mod/ITB_Access/scripts/init.lua)
NAME="ITB_Access-$VERSION"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
OUT="$WORK/$NAME"
mkdir -p "$OUT/installer" "$OUT/mod"

cmp third_party/nvdaControllerClient/nvdaControllerClient.dll mod/ITB_Access/native/nvdaControllerClient.dll
for file in itb_access UniversalSpeech nvdaControllerClient; do test -s "mod/ITB_Access/native/$file.dll"; done
cp -r mod/ITB_Access "$OUT/mod/"
cp installer/*.cmd "$OUT/"
cp third_party/ITB-ModLoader/*.zip "$OUT/installer/"
# Windows PowerShell 5.1 reads scripts without a mark in the local code page
for file in installer/*.ps1; do
	{ printf '\xef\xbb\xbf'; sed 's/\r*$/\r/' "$file"; } > "$OUT/installer/$(basename "$file")"
done
# plain text for Notepad: no signs in front of the headings
plain() { sed -e 's/^#* //' -e 's/\r*$/\r/' "$1" > "$OUT/$2"; }
plain README.md README.txt
plain docs/KEYS.md KEYS.txt
plain CHANGELOG.md CHANGES.txt

mkdir -p dist
rm -f "dist/$NAME.zip"
(cd "$WORK" && find "$NAME" -exec touch -d '2000-01-01 00:00:00 UTC' {} + && find "$NAME" | sort | zip -q -X -@ "$NAME.zip")
mv "$WORK/$NAME.zip" dist/
echo "dist/$NAME.zip, $(stat -c %s "dist/$NAME.zip") bytes"
