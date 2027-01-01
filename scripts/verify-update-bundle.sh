#!/usr/bin/env bash
# Exercise the actual packaged app, including the nested code needed at install time.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
app="${1:-$root/dist/Hype.app}"
plist="$app/Contents/Info.plist"
framework="$app/Contents/Frameworks/Sparkle.framework"
version="$(cat "$root/VERSION")"
fail() { echo "error: $1 in $app" >&2; exit 1; }
expect() {
  if [[ "$(plutil -extract "$1" raw -o - "$plist")" != "$2" ]]; then
    fail "Unexpected $1"
  fi
}

expect CFBundleIdentifier com.hype.app
expect CFBundleShortVersionString "$version"
expect CFBundleVersion "$version"
expect SUFeedURL https://github.com/mweingartner/hype/releases/latest/download/appcast.xml
expect SURequireSignedFeed true
expect SUSignedFeedFailureExpirationInterval 0
expect SURequireFeedBundleIdentifier true
expect SUVerifyUpdateBeforeExtraction true
expect SUAllowsPackageUpdates false
expect SUSendProfileInfo false
expect SUEnableAutomaticChecks true
expect SUScheduledCheckInterval 86400
expect SUAutomaticallyUpdate false
[[ "$(plutil -extract SUPublicEDKey raw -o - "$plist" | base64 -D | wc -c)" -eq 32 ]] ||
  fail "Invalid Sparkle public key"
[[ -L "$framework/Versions/Current" ]] || fail "Missing Sparkle version link"
[[ -x "$framework/Autoupdate" ]] || fail "Missing Autoupdate"
[[ -x "$framework/Updater.app/Contents/MacOS/Updater" ]] || fail "Missing Updater.app"
[[ -s "$app/Contents/Resources/Sparkle-LICENSE.txt" ]] || fail "Missing Sparkle license"
for service in Downloader Installer; do
  [[ -x "$framework/XPCServices/$service.xpc/Contents/MacOS/$service" ]] || fail "Missing $service.xpc"
done
otool -L "$app/Contents/MacOS/Hype" | grep -F '@rpath/Sparkle.framework/' >/dev/null ||
  fail "Missing Sparkle dependency"
otool -l "$app/Contents/MacOS/Hype" | grep -F 'path @executable_path/../Frameworks ' >/dev/null ||
  fail "Missing framework run path"
codesign --verify --deep --strict "$app"
echo "Verified Hype $version update settings, framework, helpers and code signatures."
