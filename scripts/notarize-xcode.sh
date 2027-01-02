#!/usr/bin/env bash
# Use the signed-in Xcode team on release Macs without a notarytool profile.
# Usage: notarize-xcode.sh Hype.app new-working-directory [signed-image.dmg]
set -euo pipefail
app="$1"
work="$2"
image="${3:-}"
archive="$work/Hype.xcarchive"
submission="$archive/Products/Applications/Hype.app"
mkdir "$work"
mkdir -p "$archive/Products/Applications"
ditto "$app" "$submission"

# Xcode submits app archives. Apple's service also issues tickets for signed
# nested products. Use a disposable copy as the container, never the shipped app.
if [[ -n "$image" ]]; then
  codesign --verify --strict "$image"
  cp "$image" "$submission/Contents/Resources/"
  codesign --force --timestamp --options runtime --sign "$HYPE_CODESIGN_IDENTITY" "$submission"
fi
codesign --verify --deep --strict "$submission"
team="$(codesign -dv --verbose=4 "$submission" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
[[ "$team" =~ ^[A-Z0-9]{10}$ ]] || { echo "Missing Apple signing team" >&2; exit 1; }
python3 - "$work" "$app" "$team" "$(lipo -archs "$app/Contents/MacOS/Hype")" <<'PY'
import datetime
import os
import plistlib
import sys
from pathlib import Path

work, app = map(Path, sys.argv[1:3])
team, archs = sys.argv[3:]
info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
properties = {k: info[k] for k in ("CFBundleIdentifier", "CFBundleVersion", "CFBundleShortVersionString")}
properties.update(ApplicationPath="Applications/Hype.app", Architectures=archs.split(),
                  SigningIdentity=os.environ["HYPE_CODESIGN_IDENTITY"], Team=team,
                  IconPaths=["Applications/Hype.app/Contents/Resources/AppIcon.icns"])
archive = dict(ApplicationProperties=properties, ArchiveVersion=2, Name="Hype", SchemeName="Hype",
               CreationDate=datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None))
options = dict(method="developer-id", destination="upload", teamID=team,
               signingStyle="manual", signingCertificate="Developer ID Application")
(work / "Hype.xcarchive/Info.plist").write_bytes(plistlib.dumps(archive))
(work / "export.plist").write_bytes(plistlib.dumps(options))
PY
xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$work/export.plist" \
  -exportPath "$work/exported"
# Poll the same submission until Apple has processed it. Never re-upload on retry.
for attempt in {1..60}; do
  if xcodebuild -exportNotarizedApp -archivePath "$archive" -exportPath "$work/notarized" \
      >"$work/status.log" 2>&1; then
    if [[ -n "$image" ]]; then
      cmp "$work/notarized/Hype.app/Contents/Resources/${image##*/}" "$image"
    fi
    exit 0
  fi
  grep -Eiq 'processing|in progress|not ready' "$work/status.log" || break
  sleep 15
done
cat "$work/status.log" >&2
exit 1
