#!/bin/bash
# Synthesise the sample script with `say`, run it through on-device speech
# recognition and the Aligner, and check the cursor reaches the end without regressing
# more than 3 tokens. The check tool is wrapped in a tiny .app and launched with `open`
# so macOS attributes the Speech Recognition permission prompt to it (first run prompts).
set -euo pipefail
cd "$(dirname "$0")/.."
SCRIPT="${1:-Sources/NotchReader/Resources/SampleScript.txt}"
AUDIO="${2:-/tmp/nr_test.aiff}"
echo "==> synthesising $SCRIPT -> $AUDIO"
say -v Samantha -o "$AUDIO" -f "$SCRIPT" 2>/dev/null || say -o "$AUDIO" -f "$SCRIPT"
echo "==> building nr-align-check"
swift build --product nr-align-check 2>&1 | grep -Ev '^\[|unsafeFlags' || true
BIN="$(swift build --product nr-align-check --show-bin-path)/nr-align-check"
APP="build/nr-align-check.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/nr-align-check"
sed -e 's|<string>Notch</string>|<string>nr-align-check</string>|' \
    -e 's|com.notchreader.app|com.notchreader.app.aligncheck|' \
    Sources/NotchReader/Resources/Info.plist > "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" 2>/dev/null
OUT="$(mktemp -t nr-align-out)"; ERR="$(mktemp -t nr-align-err)"; RES="$(mktemp -t nr-align-res)"
echo "==> running (Speech Recognition permission prompt may appear the first time)"
open -W --stdout "$OUT" --stderr "$ERR" "$(pwd)/$APP" --args --script "$(cd "$(dirname "$SCRIPT")" && pwd)/$(basename "$SCRIPT")" --audio "$AUDIO" --result "$RES" ${NR_TRACE:+--trace}
cat "$OUT"
grep -q "RESULT: PASS" "$RES" 2>/dev/null
