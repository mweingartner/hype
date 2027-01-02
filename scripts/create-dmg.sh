#!/usr/bin/env bash
# Package the exact stapled app. The release script notarizes the resulting DMG.
set -euo pipefail
[[ $# == 2 && "$1" == */Hype.app && "$2" == *.dmg && ! -e "$2" ]] || {
  echo "Usage: scripts/create-dmg.sh /path/to/Hype.app /path/to/new.dmg" >&2
  exit 1
}
[[ "${HYPE_CODESIGN_IDENTITY:-}" == "Developer ID Application: "* ]] || {
  echo "Set HYPE_CODESIGN_IDENTITY to the Developer ID Application certificate name." >&2
  exit 1
}
scripts="$(cd "$(dirname "$0")" && pwd)"
app="$(cd "$1" && pwd)"
"$scripts/verify-update-bundle.sh" "$app"
xcrun stapler validate "$app"
spctl --assess --type execute "$app"
version="$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
xcrun swift "$scripts/dmg/Background.swift" "$work/background.tiff"
uvx --from 'dmgbuild==2.0.0' dmgbuild -s "$scripts/dmg/settings.py" \
  -D "app=$app" -D "background=$work/background.tiff" "Hype $version" "$work/Hype.dmg"
codesign --sign "$HYPE_CODESIGN_IDENTITY" --timestamp --identifier com.hype.app.dmg "$work/Hype.dmg"
codesign --verify --strict "$work/Hype.dmg"
mv "$work/Hype.dmg" "$2"
