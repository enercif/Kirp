#!/bin/bash
# Builds build/kirp-<version>.dmg and the cask for it.
# usage: release/build.sh <signing identity>, with dmgbuild in the PATH
set -euo pipefail
cd "$(dirname "$0")/.."

# Signed below: Xcode would want a team, and Apple's certificates contain an email address.
xcodebuild build -quiet -project kirp.xcodeproj -scheme kirp -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build/release \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=

app=build/release/Build/Products/Release/Kirp.app
# Removes the paths of the machine it was built on.
strip -S -x "$app/Contents/MacOS/Kirp"
codesign --force --sign "$1" --options runtime --entitlements release/kirp.entitlements "$app"
codesign --verify --deep --strict "$app"
if grep -rqa "$HOME" "$app"; then echo "The app contains $HOME" >&2; exit 1; fi

version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
dmg="build/kirp-$version.dmg"
rm -f "$dmg"
dmgbuild -s release/dmg.py -D app="$app" Kirp "$dmg"
sed -e "s/VERSION/$version/" -e "s/SHA256/$(shasum -a 256 "$dmg" | cut -d' ' -f1)/" release/kirp.rb > build/kirp.rb
echo "$dmg"
