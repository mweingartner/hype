#!/usr/bin/env bash
# Build the complete stable GitHub release. Upload only with --publish.
set -euo pipefail

fail() { echo "error: $*" >&2; exit 1; }
[[ $# -ge 1 && $# -le 2 && "$1" == *.md && -s "$1" && "${2:-}" =~ ^(--publish)?$ ]] ||
  fail "usage: scripts/release-mac.sh notes.md [--publish]"
notes="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
cd "$(dirname "$0")/.."
repo=mweingartner/hype
account=com.hype.app
version="$(cat VERSION)"
[[ "$version" =~ ^[1-9][0-9]{0,3}\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)$ ]] || fail "Invalid VERSION"
tag="v$version"
url="https://github.com/$repo/releases"
archive="Hype-$version.zip"
dmg="Hype-$version.dmg"
out="dist/$tag"
app=dist/Hype.app
tools=.build/artifacts/sparkle/Sparkle/bin

[[ "${HYPE_CODESIGN_IDENTITY:-}" == "Developer ID Application: "* ]] || fail "Set HYPE_CODESIGN_IDENTITY to your Developer ID Application certificate name."
command -v uvx >/dev/null || fail "Install uv for the disk image builder."
[[ ! -e "$out" ]] || fail "Move the previous $out aside before preparing this version again."
[[ -z "$(git status --porcelain)" ]] || fail "Use a clean checkout with committed release files."
commit="$(git rev-parse HEAD)"
if [[ "${2:-}" == --publish ]]; then
  [[ "$(gh api "repos/$repo/commits/$tag" --jq .sha)" == "$commit" ]] ||
    fail "Push the $tag tag for HEAD before publishing."
fi
stable="$(gh api --paginate "repos/$repo/releases" --jq '.[] | select(.draft == false and .prerelease == false) | .tag_name')"
latest="$(printf '%s\n' "$stable" | awk '/^v[0-9]+\.[0-9]+\.[0-9]+$/' | sort -V | tail -1)"
if [[ -n "$latest" ]]; then
  [[ "$tag" != "$latest" && "$(printf '%s\n' "$latest" "$tag" | sort -V | tail -1)" == "$tag" ]] ||
    fail "VERSION must be newer than $latest."
fi

HYPE_SKIP_CODESIGN=0 HYPE_BUILD_CONFIGURATION=release script/build_and_run.sh --package
[[ "$(plutil -extract SUPublicEDKey raw -o - "$app/Contents/Info.plist")" == "$("$tools/generate_keys" --account "$account" -p)" ]] ||
  fail "The Hype Sparkle signing key is missing or does not match this app."

work="$(mktemp -d "$PWD/dist/.release.XXXXXX")"
trap 'rm -rf "$work"' EXIT
if [[ -n "${HYPE_NOTARY_PROFILE:-}" ]]; then
  ditto -c -k --sequesterRsrc --keepParent "$app" "$work/submission.zip"
  xcrun notarytool submit "$work/submission.zip" --keychain-profile "$HYPE_NOTARY_PROFILE" --wait
  xcrun stapler staple "$app"
else
  scripts/notarize-xcode.sh "$app" "$work/app"
  app="$work/app/notarized/Hype.app"
fi
xcrun stapler validate "$app"
spctl --assess --type execute "$app"

# Regenerate the final ZIP after stapling. Work in a fresh directory so no
# unrelated files, stale appcast items or previous builds can enter this feed.
stage="$work/assets"
mkdir "$stage"
ditto -c -k --sequesterRsrc --keepParent "$app" "$stage/$archive"
cp "$notes" "$stage/Hype-$version.md"
"$tools/generate_appcast" --account "$account" --maximum-deltas 0 --embed-release-notes \
  --link "$url/tag/$tag" --download-url-prefix "$url/download/$tag/" "$stage"
feed="$stage/appcast.xml"
field() { xmllint --nonet --xpath "string($1)" "$feed"; }
"$tools/sign_update" --account "$account" --verify "$feed"
[[ "$(field '/rss/channel/*[local-name()="bundleIdentifier"]')" == "$account" ]] || fail "Wrong bundle ID."
[[ "$(field '/rss/channel/item/*[local-name()="version"]')" == "$version" ]] || fail "Wrong build."
[[ "$(field '/rss/channel/item/*[local-name()="shortVersionString"]')" == "$version" ]] || fail "Wrong version."
[[ "$(field '/rss/channel/item/enclosure/@url')" == "$url/download/$tag/$archive" ]] || fail "Wrong download URL."
[[ "$(field '/rss/channel/item/enclosure/@length')" == "$(stat -f %z "$stage/$archive")" ]] || fail "Wrong archive length."
signature="$(field '/rss/channel/item/enclosure/@*[local-name()="edSignature"]')"
"$tools/sign_update" --account "$account" --verify "$stage/$archive" "$signature"
# Sparkle scans the staging directory. Only add the installer after verifying
# the ZIP enclosure so the DMG can never displace the update payload.
scripts/create-dmg.sh "$app" "$stage/$dmg"
if [[ -n "${HYPE_NOTARY_PROFILE:-}" ]]; then
  xcrun notarytool submit "$stage/$dmg" --keychain-profile "$HYPE_NOTARY_PROFILE" --wait
else
  scripts/notarize-xcode.sh "$app" "$work/image" "$stage/$dmg"
fi
xcrun stapler staple "$stage/$dmg"
scripts/verify-dmg.sh "$stage/$dmg" "$stage/$archive"
for file in "$archive" "$dmg"; do
  (cd "$stage" && shasum -a 256 "$file" > "$file.sha256")
done
mv "$stage" "$out"
echo "Verified $tag release assets in $out"

if [[ "${2:-}" == --publish ]]; then
  # Present the installer first on GitHub. Keep Sparkle's signed notes intact.
  {
    printf '[Download Hype %s for Mac](%s/download/%s/%s)\n\n' "$version" "$url" "$tag" "$dmg"
    printf 'Open the disk image and drag Hype to Applications.\n\n'
    cat "$out/Hype-$version.md"
  } > "$work/github.md"
  gh release create "$tag" --repo "$repo" --verify-tag --latest --title "Hype $version" \
    --notes-file "$work/github.md" "$out/$dmg" "$out/$dmg.sha256" \
    "$out/$archive" "$out/$archive.sha256" "$out/appcast.xml"
fi
