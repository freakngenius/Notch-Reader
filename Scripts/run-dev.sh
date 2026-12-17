#!/bin/bash
# Debug build assembled as an .app, launched through LaunchServices with the capture-visible
# flag and verbose logging. Launching the bare binary from a shell makes TCC attribute
# microphone/speech requests to the shell's parent app, so always go through `open`.
# Usage: Scripts/run-dev.sh [extra flags, e.g. --play-sample --open-editor --snapshot DIR]
set -euo pipefail
cd "$(dirname "$0")/.."
Scripts/build-app.sh --debug >/dev/null
LOG="${NR_LOG:-/tmp/notchreader-dev.log}"
pkill -x "Notch" 2>/dev/null || true
sleep 0.3
open "$(pwd)/build/Notch.app" --args --capture-visible --verbose --log "$LOG" "$@"
echo "launched build/Notch.app (log: $LOG)"
