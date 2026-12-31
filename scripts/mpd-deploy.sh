#!/bin/bash
#
# mpd deploy-gate wrapper. Builds Hype and installs Hype.app into /Applications
# via the existing deploy path (script/build_and_run.sh --deploy: build → bundle
# → local-codesign → ditto into /Applications). Use the selected Xcode unless
# the caller supplies a different developer directory.
set -uo pipefail

export DEVELOPER_DIR="${DEVELOPER_DIR:-$(xcode-select -p)}"

exec script/build_and_run.sh --deploy
