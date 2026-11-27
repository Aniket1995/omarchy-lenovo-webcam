#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="$REPO_DIR/bin/webcam-ctl"

echo "Testing webcam-ctl status JSON output..."
STATUS_JSON="$("$BIN" status)"
echo "Output: $STATUS_JSON"

# Verify JSON contains expected fields
echo "$STATUS_JSON" | grep -q '"connected"'
echo "$STATUS_JSON" | grep -q '"enabled"'
echo "$STATUS_JSON" | grep -q '"device"'
echo "$STATUS_JSON" | grep -q '"brightness"'
echo "$STATUS_JSON" | grep -q '"backlight_compensation"'

echo "Testing webcam-ctl preset options..."
"$BIN" preset middle >/dev/null

echo "All webcam-ctl tests passed successfully."
