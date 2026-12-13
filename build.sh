#!/bin/bash
# Makes the zip from package/ (rebuild package/EnvironmentalControls/EnvironmentalControls.pck first with pack.gd, see the README):
#   out/EnvironmentalControls-<version>.zip   the Thunderstore upload
set -e
cd "$(dirname "$0")"
mkdir -p out
V=$(python3 -c "import json;print(json.load(open('thunderstore/manifest.json'))['version_number'])")
T=$(mktemp -d)
cp thunderstore/manifest.json thunderstore/README.md thunderstore/CHANGELOG.md thunderstore/icon.png $T/
cp LICENSE $T/
mkdir -p $T/GDWeave/mods/EnvironmentalControls
cp package/EnvironmentalControls/manifest.json package/EnvironmentalControls/EnvironmentalControls.pck $T/GDWeave/mods/EnvironmentalControls/
(cd $T && zip -qr - .) > out/EnvironmentalControls-$V.zip
rm -rf $T
echo "out/EnvironmentalControls-$V.zip"
