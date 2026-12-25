#!/bin/bash
# Build Release and replace /Applications/ASMO.app (data lives in the app container and is kept); install the
# `asmo` command and its agent skill.
set -euo pipefail
cd "$(dirname "$0")/.."
derived="$PWD/DerivedData/release"
mkdir -p "$PWD/DerivedData"
xcodebuild -project ASMO.xcodeproj -scheme ASMO -configuration Release -destination 'platform=macOS' \
    -derivedDataPath "$derived" CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= ARCHS=arm64 ONLY_ACTIVE_ARCH=YES -skipMacroValidation -skipPackagePluginValidation build > "$derived.log" 2>&1 || true
grep -E "error:|BUILD" "$derived.log" | head -20 || true
grep -q "BUILD SUCCEEDED" "$derived.log" || { echo "build failed" >&2; exit 1; }
built="$derived/Build/Products/Release/ASMO.app"
[[ -d "$built" ]] || { echo "build failed" >&2; exit 1; }
# The command and the skill ride inside the app, as in the download.
swift build -c release --product asmo --arch arm64 > /dev/null
mkdir -p "$built/Contents/Helpers"
cp "$(swift build -c release --product asmo --arch arm64 --show-bin-path)/asmo" "$built/Contents/Helpers/asmo"
cp skill/asmo/SKILL.md "$built/Contents/Resources/asmo-skill.md"
# macOS remembers permissions (folders, Calendar, Reminders) by the signer: signed like the download (Developer ID)
# when this Mac can, so installing over it asks nothing again; else with the Apple Development certificate. An
# ad-hoc build looks like a new app every time.
identities=$(security find-identity -v -p codesigning 2>/dev/null || true)
identity=$(echo "$identities" | awk -F'"' '/Developer ID Application/ {print $2; exit}')
[[ -n "$identity" ]] || identity=$(echo "$identities" | awk -F'"' '/Apple Development/ {print $2; exit}')
if [[ -n "$identity" ]]; then
    codesign --force --options runtime --sign "$identity" "$built/Contents/Helpers/asmo" > /dev/null 2>&1 || true
    codesign --force --options runtime --entitlements Config/ASMO.Mac.entitlements --sign "$identity" "$built" > /dev/null 2>&1 \
        && echo "Signed with $identity" || echo "Signing failed; keeping the ad-hoc build" >&2
fi
# Quit it the way ⌘Q does (what was just written is saved); by force only if it doesn't answer.
/usr/bin/pgrep -x ASMO > /dev/null && /usr/bin/osascript -e 'with timeout of 8 seconds' -e 'tell application id "com.realallensong.asmo" to quit' -e 'end timeout' > /dev/null 2>&1 || true
for _ in {1..40}; do /usr/bin/pgrep -x ASMO > /dev/null || break; sleep 0.2; done
/usr/bin/pkill -x ASMO 2>/dev/null || true
sleep 0.5
if [[ -d /Applications/ASMO.app ]]; then
    mkdir -p dist && rm -rf dist/ASMO.previous.app && mv /Applications/ASMO.app dist/ASMO.previous.app
fi
cp -R "$built" /Applications/ASMO.app
# Only the installed copy should be found by Spotlight/Launchpad.
for copy in "$built" "$PWD/dist/ASMO.previous.app" "$PWD/DerivedData/mac/Build/Products/Debug/ASMO.app"; do
    [[ -e "$copy" ]] && /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$copy" 2>/dev/null || true
done
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/ASMO.app
/usr/bin/open -g /Applications/ASMO.app
# Building registers the copies in DerivedData again; leave only the installed one.
sleep 1
for copy in "$PWD"/DerivedData/*/Build/Products/*/ASMO.app; do
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$copy" 2>/dev/null || true
done
echo "Installed /Applications/ASMO.app"
# The `asmo` command is the one inside the app, so it is updated with it.
mkdir -p ~/.local/bin && ln -sf /Applications/ASMO.app/Contents/Helpers/asmo ~/.local/bin/asmo
echo "Linked ~/.local/bin/asmo"
# The skill for Claude Code and Codex, and the Claude desktop app's MCP entry.
~/.local/bin/asmo setup --skill skill/asmo/SKILL.md
# Don't let build leftovers pile up.
"$(dirname "$0")/clean.sh"
