#!/bin/zsh
# Regenerates docs/*.png by rendering the real UI with sample monitors (no permissions,
# displays or saved presets involved).
set -euo pipefail
cd "$(dirname "$0")/.."
./build.sh
build/MonitorArranger.app/Contents/MacOS/MonitorArranger --snapshot docs
