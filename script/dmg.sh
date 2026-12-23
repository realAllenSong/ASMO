#!/bin/bash
# The first download: a disk image whose window holds one thing: 逐日. A double-click puts it in Applications and
# opens it (ASMO/Services/Installer.swift); nothing dragged by hand could open by itself. Updates keep using the zip.
#   script/dmg.sh <ASMO.app> <out.dmg>
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:?ASMO.app}"; out="${2:?out.dmg}"
rm -f "$out"
uv tool run --from 'dmgbuild==1.6.5' dmgbuild -s script/dmg/settings.py -D app="$app" -D background="$PWD/script/dmg/background.tiff" \
    -D icon="$app/Contents/Resources/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$app/Contents/Info.plist").icns" \
    "逐日" "$out" > /dev/null
# The app on it must still be exactly what was signed (a Finder flag set on it breaks its seal).
mount=$(mktemp -d); hdiutil attach -nobrowse -noautoopen -readonly -mountpoint "$mount" "$out" > /dev/null
codesign --verify --deep --strict "$mount/ASMO.app" && ok=1 || ok=0
hdiutil detach "$mount" -quiet; rmdir "$mount" 2>/dev/null || true
[[ $ok == 1 ]] || { echo "The app on the disk image fails its signature check." >&2; exit 1; }
echo "Built $out ($(du -h "$out" | cut -f1))"
