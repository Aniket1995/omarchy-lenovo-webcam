#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="$REPO_DIR/bin/webcam-ctl"

echo "Checking bash syntax for bin/webcam-ctl..."
bash -n "$BIN"

echo "Testing webcam-ctl status JSON output..."
STATUS_JSON="$("$BIN" status)"
echo "Output: $STATUS_JSON"

echo "$STATUS_JSON" | grep -q '"connected"'
echo "$STATUS_JSON" | grep -q '"enabled"'
echo "$STATUS_JSON" | grep -q '"device"'
echo "$STATUS_JSON" | grep -q '"brightness"'
echo "$STATUS_JSON" | grep -q '"backlight_compensation"'

echo "Testing set_control validation..."
if "$BIN" set invalid_control 10 >/dev/null 2>&1; then
  echo "FAIL: invalid control should have been rejected" >&2
  exit 1
fi
if "$BIN" set brightness '10;id' >/dev/null 2>&1; then
  echo "FAIL: non-integer value should have been rejected" >&2
  exit 1
fi

echo "Testing mocked autotune / preset / strict USB binding..."
TEST_DIR="$(mktemp -d)"
trap 'rm -rf "$TEST_DIR"' EXIT

MOCK_BIN="$TEST_DIR/bin"
TEST_TMP="$TEST_DIR/tmp"
mkdir -p "$MOCK_BIN" "$TEST_TMP"
LOG_FILE="$TEST_DIR/v4l2.log"

cat > "$MOCK_BIN/v4l2-ctl" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "${MOCK_V4L2_LOG}"
if [[ "$*" == *"--info"* ]]; then
  echo "Card type: Lenovo 300 FHD Webcam"
elif [[ "$*" == *"--all"* ]]; then
  echo "Video Capture"
elif [[ "$*" == *"-C "* ]]; then
  printf "brightness: 0\ncontrast: 32\ngamma: 106\ngain: 0\nbacklight_compensation: 3\nsharpness: 3\nsaturation: 53\n"
fi
EOF

chmod +x "$MOCK_BIN/v4l2-ctl"

# Check if the real Lenovo 17ef:4831 USB device is attached on this host.
HAS_LENOVO=0
for d in /sys/bus/usb/devices/*; do
  if [[ -f "$d/idVendor" && -f "$d/idProduct" ]] \
     && [[ "$(cat "$d/idVendor" 2>/dev/null)" == "17ef" ]] \
     && [[ "$(cat "$d/idProduct" 2>/dev/null)" == "4831" ]]; then
    HAS_LENOVO=1
    break
  fi
done

if (( ! HAS_LENOVO )); then
  echo "Lenovo 17ef:4831 not connected: verifying zero fallback to other cameras..."
  if echo "$STATUS_JSON" | grep -q '"device":"/dev/video'; then
    echo "FAIL: webcam-ctl must not fall back to a non-Lenovo /dev/video* node ($STATUS_JSON)" >&2
    exit 1
  fi
  : > "$LOG_FILE"
  if env PATH="$MOCK_BIN:$PATH" MOCK_V4L2_LOG="$LOG_FILE" "$BIN" preset middle >/dev/null 2>&1; then
    echo "FAIL: preset must fail when Lenovo webcam is disconnected" >&2
    exit 1
  fi
  if env PATH="$MOCK_BIN:$PATH" MOCK_V4L2_LOG="$LOG_FILE" "$BIN" set brightness 5 >/dev/null 2>&1; then
    echo "FAIL: set must fail when Lenovo webcam is disconnected" >&2
    exit 1
  fi
  if env PATH="$MOCK_BIN:$PATH" MOCK_V4L2_LOG="$LOG_FILE" "$BIN" autotune >/dev/null 2>&1; then
    echo "FAIL: autotune must fail when Lenovo webcam is disconnected" >&2
    exit 1
  fi
  test ! -s "$LOG_FILE" || { echo "FAIL: disconnected Lenovo must never invoke v4l2-ctl" >&2; exit 1; }
fi

echo "Testing static checks: strict USB binding, Device Caps filter, timeouts, debounced QML, no pkexec sh -c..."
! grep -q 'pkexec sh -c' "$BIN"
! grep -q 'webcam-studio' "$BIN"
! grep -q 'echo "/dev/video2"' "$BIN"
! grep -q 'echo "/dev/video0"' "$BIN"
grep -q 'Device Caps' "$BIN"
grep -q 'sort -V' "$BIN"
! grep -qE '(^|[[:space:]])v4l2-ctl[[:space:]]' "$BIN" || grep -nE '(^|[[:space:]])v4l2-ctl[[:space:]]' "$BIN" | grep -vq 'timeout -k 1' && {
  echo "FAIL: found bare v4l2-ctl invocation without timeout" >&2
  exit 1
} || true
! grep -q 'Util.execDetached' "$REPO_DIR/Panel.qml"
grep -q 'controlDebounceTimer' "$REPO_DIR/Panel.qml"
grep -q '!controlDebounceTimer.running' "$REPO_DIR/Panel.qml"

echo "Testing Device Caps filter against metadata-only vs capture v4l2-ctl output..."
dev_caps_filter='awk '\''/Device Caps[[:space:]]*:/{flag=1; next} flag && /^[^[:space:]]/{flag=0} flag'\'''
meta_sample=$'\tCapabilities     : 0x84a00001\n\t\tVideo Capture\n\t\tMetadata Capture\n\tDevice Caps      : 0x04a00000\n\t\tMetadata Capture\nMedia Driver Info:'
cap_sample=$'\tCapabilities     : 0x84a00001\n\t\tVideo Capture\n\t\tMetadata Capture\n\tDevice Caps      : 0x04200001\n\t\tVideo Capture\nMedia Driver Info:'
if printf '%s\n' "$meta_sample" | eval "$dev_caps_filter" | grep -q "Video Capture"; then
  echo "FAIL: Device Caps filter falsely matched metadata-only node" >&2
  exit 1
fi
printf '%s\n' "$cap_sample" | eval "$dev_caps_filter" | grep -q "Video Capture" || {
  echo "FAIL: Device Caps filter missed capture node" >&2
  exit 1
}

echo "All webcam-ctl tests passed successfully."
