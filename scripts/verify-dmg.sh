#!/usr/bin/env bash
# Check the final signed disk image and a Finder-style copy against the Sparkle ZIP.
set -euo pipefail
[[ $# == 2 && -f "$1" && -f "$2" ]] || {
  echo "Usage: scripts/verify-dmg.sh Hype-X.Y.Z.dmg Hype-X.Y.Z.zip" >&2
  exit 1
}
scripts="$(cd "$(dirname "$0")" && pwd)"
codesign --verify --strict "$1"
xcrun stapler validate "$1"
spctl --assess --type open --context context:primary-signature "$1"

work="$(mktemp -d)"
volume="$work/volume"
mounted=false
cleanup() {
  if [[ "$mounted" == true ]]; then
    diskutil eject "$volume" || return 1
  fi
  rm -rf "$work"
}
trap cleanup EXIT
mkdir "$volume"
diskutil image attach --readOnly --nobrowse --mountPoint "$volume" "$1" >/dev/null
mounted=true
[[ -d "$volume/Hype.app" && ! -L "$volume/Hype.app" ]] || {
  echo "Missing Hype application" >&2
  exit 1
}
[[ -L "$volume/Applications" && "$(readlink "$volume/Applications")" == /Applications ]] || {
  echo "Invalid Applications shortcut" >&2
  exit 1
}
[[ -s "$volume/.DS_Store" && -s "$volume/.background.tiff" ]] || {
  echo "Missing Finder layout" >&2
  exit 1
}
ditto "$volume/Hype.app" "$work/Hype.app"
ditto -x -k "$2" "$work/zip"
"$scripts/verify-update-bundle.sh" "$work/Hype.app"
xcrun stapler validate "$work/Hype.app"
spctl --assess --type execute "$work/Hype.app"
python3 - "$work" <<'PY'
import hashlib
import sys
from pathlib import Path

work = Path(sys.argv[1])
def contents(root):
    # Do not follow Sparkle's framework links when walking the two trees.
    result = {}
    for item in root.rglob("*"):
        if item.is_symlink():
            value = ("link", item.readlink())
        elif item.is_file():
            value = ("file", hashlib.sha256(item.read_bytes()).digest())
        else:
            value = ("directory",)
        result[item.relative_to(root)] = value
    return result

if contents(work / "Hype.app") != contents(work / "zip/Hype.app"):
    sys.exit("The DMG and Sparkle ZIP contain different apps")
print("Verified the Applications shortcut and identical Hype bundles in both downloads.")
PY
