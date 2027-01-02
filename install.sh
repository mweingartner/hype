#!/usr/bin/env bash
# Use the same metadata, Sparkle helpers, resources and signing as normal builds.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$ROOT_DIR/script/build_and_run.sh" --deploy
