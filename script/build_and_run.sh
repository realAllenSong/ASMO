#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
derived="$PWD/DerivedData/mac"
app="$derived/Build/Products/Debug/ASMO.app"
# Signed the same way every build when an Apple Development certificate and a team are set up (ASMO_TEAM, or
# DEVELOPMENT_TEAM in Config/Personal.xcconfig): macOS then remembers what the Debug copy was allowed (folders,
# Calendar) instead of asking again after each build. Without them, an ad-hoc signature (asks again each time).
team="${ASMO_TEAM:-$(awk -F= '/^DEVELOPMENT_TEAM/ {gsub(/[ \t]/, "", $2); print $2}' Config/Personal.xcconfig 2>/dev/null || true)}"
if [[ -n "$team" ]] && security find-identity -v -p codesigning 2>/dev/null | grep -q "Apple Development"; then
    signing=(CODE_SIGN_IDENTITY="Apple Development" DEVELOPMENT_TEAM="$team" CODE_SIGN_STYLE=Manual)
else
    signing=(CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=)
fi
xcodebuild -project ASMO.xcodeproj -scheme ASMO -destination 'platform=macOS' \
    -derivedDataPath "$derived" "${signing[@]}" -skipMacroValidation -skipPackagePluginValidation build

/usr/bin/pkill -f "^$app/Contents/MacOS/ASMO$" 2>/dev/null || true
/usr/bin/open -n "$app"
if [[ "${1:-}" == --verify ]]; then
    for attempt in {1..15}; do
        if /usr/bin/pgrep -f "^$app/Contents/MacOS/ASMO$" >/dev/null; then exit 0; fi
        sleep 0.25
    done
    printf 'ASMO did not stay running.\n' >&2
    exit 1
fi
