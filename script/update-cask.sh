#!/bin/bash
# After a release is published: point the Homebrew cask (realAllenSong/homebrew-tap, Casks/asmo.rb) at it.
#   script/update-cask.sh 2.12        # uses dist/ASMO-v2.12-macOS.zip for the checksum
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:?version, e.g. 2.12}"
zip="dist/ASMO-v$version-macOS.zip"
[[ -f "$zip" ]] || { echo "no $zip" >&2; exit 1; }
sum=$(shasum -a 256 "$zip" | cut -d' ' -f1)
path=Casks/asmo.rb
repo=realAllenSong/homebrew-tap
current=$(gh api "repos/$repo/contents/$path" -q .sha)
gh api "repos/$repo/contents/$path" -q .content | base64 -d \
    | sed -E "s/^  version \".*\"/  version \"$version\"/; s/^  sha256 \".*\"/  sha256 \"$sum\"/" > /tmp/asmo-cask.$$.rb
grep -q "version \"$version\"" /tmp/asmo-cask.$$.rb || { echo "couldn't set the version" >&2; exit 1; }
gh api -X PUT "repos/$repo/contents/$path" -f message="asmo $version" -f sha="$current" \
    -f content="$(base64 -i /tmp/asmo-cask.$$.rb)" -q .content.html_url
rm -f /tmp/asmo-cask.$$.rb
