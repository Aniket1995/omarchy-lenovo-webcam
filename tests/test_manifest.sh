#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "Validating Omarchy plugin manifest..."
omarchy plugin validate "$REPO_DIR"

echo "Checking required repository files..."
test -f "$REPO_DIR/manifest.json"
test -f "$REPO_DIR/Panel.qml"
test -f "$REPO_DIR/WebcamSliderRow.qml"
test -f "$REPO_DIR/Model.js"
test -x "$REPO_DIR/bin/webcam-ctl"
test -f "$REPO_DIR/assets/camera.svg"
test -f "$REPO_DIR/preview.png"
test -f "$REPO_DIR/README.md"
test -f "$REPO_DIR/LICENSE"

echo "Plugin structure validation passed."
