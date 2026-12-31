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

echo "Testing WEBCAM_CMD_TIMEOUT validation..."
for bad_t in "" "0" "abc" "-1"; do
  if WEBCAM_CMD_TIMEOUT="$bad_t" "$BIN" status >/dev/null 2>&1; then
    echo "FAIL: WEBCAM_CMD_TIMEOUT='$bad_t' should have been rejected" >&2
    exit 1
  fi
done

echo "Testing static checks: strict USB binding, Device Caps filter, timeouts, debounced QML, no pkexec sh -c..."
! grep -q 'pkexec sh -c' "$BIN"
! grep -q 'webcam-studio' "$BIN"
! grep -q 'echo "/dev/video2"' "$BIN"
! grep -q 'echo "/dev/video0"' "$BIN"
grep -q 'Device Caps' "$BIN"
grep -q 'sort -V' "$BIN"
grep -q 'v4l2_run()' "$BIN"
# Strip comments, then reject any direct v4l2-ctl call except the single line inside v4l2_run().
bare_calls=$(sed 's/#.*//' "$BIN" | grep -nE '([^[:alnum:]_-]|^)(/[^[:space:]]*/)?v4l2-ctl([^[:alnum:]_-]|$)' | grep -v 'timeout -k 1 "\$CMD_TIMEOUT" v4l2-ctl' || true)
if [[ -n "$bare_calls" ]]; then
  echo "FAIL: found bare v4l2-ctl invocation without timeout:" >&2
  echo "$bare_calls" >&2
  exit 1
fi
! grep -q 'Util.execDetached' "$REPO_DIR/Panel.qml"
grep -q 'controlDebounceTimer' "$REPO_DIR/Panel.qml"
grep -q 'hasPendingWork()' "$REPO_DIR/Panel.qml"

echo "Testing restored mocked autotune (thresholds, fail-closed, zero temp files)..."
cat > "$MOCK_BIN/ffmpeg" <<'EOF'
#!/usr/bin/env bash
[[ "${MOCK_FFMPEG_FAIL:-0}" == "1" ]] && exit 1
printf '\xff\xd8\xff\xd9'
EOF
cat > "$MOCK_BIN/magick" <<'EOF'
#!/usr/bin/env bash
cat >/dev/null
[[ "${MOCK_MAGICK_FAIL:-0}" == "1" ]] && exit 1
printf '%s\n' "${MOCK_LUM:-50}"
EOF
chmod +x "$MOCK_BIN/ffmpeg" "$MOCK_BIN/magick"

# Source bin/webcam-ctl functions directly and stub readiness to test autotune paths without hardware.
AUTH_DIR="$TEST_DIR/usb"; mkdir -p "$AUTH_DIR"; echo 1 > "$AUTH_DIR/authorized"
: > "$LOG_FILE"
env -u XDG_RUNTIME_DIR TMPDIR="$TEST_TMP" PATH="$MOCK_BIN:$PATH" MOCK_V4L2_LOG="$LOG_FILE" MOCK_LUM="15" \
  bash -c 'source "$1"; USB_SYSFS="$2"; DEV="/dev/null"; is_lenovo_ready() { return 0; }; autotune >/dev/null' _ "$BIN" "$AUTH_DIR"
test -z "$(ls -A "$TEST_TMP")"
grep -q 'brightness=14' "$LOG_FILE"

: > "$LOG_FILE"
env -u XDG_RUNTIME_DIR TMPDIR="$TEST_TMP" PATH="$MOCK_BIN:$PATH" MOCK_V4L2_LOG="$LOG_FILE" MOCK_LUM="80" \
  bash -c 'source "$1"; USB_SYSFS="$2"; DEV="/dev/null"; is_lenovo_ready() { return 0; }; autotune >/dev/null' _ "$BIN" "$AUTH_DIR"
grep -q 'brightness=-6' "$LOG_FILE"

: > "$LOG_FILE"
if env -u XDG_RUNTIME_DIR TMPDIR="$TEST_TMP" PATH="$MOCK_BIN:$PATH" MOCK_V4L2_LOG="$LOG_FILE" MOCK_FFMPEG_FAIL="1" \
  bash -c 'source "$1"; USB_SYSFS="$2"; DEV="/dev/null"; is_lenovo_ready() { return 0; }; autotune >/dev/null 2>&1' _ "$BIN" "$AUTH_DIR"; then
  echo "FAIL: autotune should fail when ffmpeg fails" >&2; exit 1
fi
! grep -q -- '-c ' "$LOG_FILE"

: > "$LOG_FILE"
if env -u XDG_RUNTIME_DIR TMPDIR="$TEST_TMP" PATH="$MOCK_BIN:$PATH" MOCK_V4L2_LOG="$LOG_FILE" MOCK_MAGICK_FAIL="1" \
  bash -c 'source "$1"; USB_SYSFS="$2"; DEV="/dev/null"; is_lenovo_ready() { return 0; }; autotune >/dev/null 2>&1' _ "$BIN" "$AUTH_DIR"; then
  echo "FAIL: autotune should fail when magick fails" >&2; exit 1
fi
! grep -q -- '-c ' "$LOG_FILE"

: > "$LOG_FILE"
if env -u XDG_RUNTIME_DIR TMPDIR="$TEST_TMP" PATH="$MOCK_BIN:$PATH" MOCK_V4L2_LOG="$LOG_FILE" MOCK_LUM="bad" \
  bash -c 'source "$1"; USB_SYSFS="$2"; DEV="/dev/null"; is_lenovo_ready() { return 0; }; autotune >/dev/null 2>&1' _ "$BIN" "$AUTH_DIR"; then
  echo "FAIL: autotune should fail on non-numeric luminance" >&2; exit 1
fi
! grep -q -- '-c ' "$LOG_FILE"

echo "Testing real bin/webcam-ctl Device Caps awk/grep filter..."
meta_sample=$'\tCapabilities     : 0x84a00001\n\t\tVideo Capture\n\t\tMetadata Capture\n\tDevice Caps      : 0x04a00000\n\t\tMetadata Capture\n\n\tOther Section:\n\t\tVideo Capture'
mplan_sample=$'\tDevice Caps      : 0x04201000\n\t\tVideo Capture Multiplanar\nMedia Driver Info:'
cap_sample=$'\tCapabilities     : 0x84a00001\n\t\tMetadata Capture\n\tDevice Caps      : 0x04200001\n\t\tVideo Capture\nMedia Driver Info:'
pipeline=$(sed -n '/awk .*Device Caps/,/grep -Eq/{p}' "$BIN" | sed '1s/^[[:space:]]*| //; $s/; then$//')
if printf '%s\n' "$meta_sample" | bash -c "cat | $pipeline"; then
  echo "FAIL: real Device Caps filter matched metadata-only or post-blank-line section" >&2; exit 1
fi
if printf '%s\n' "$mplan_sample" | bash -c "cat | $pipeline"; then
  echo "FAIL: real Device Caps filter matched Multiplanar instead of exact Video Capture" >&2; exit 1
fi
printf '%s\n' "$cap_sample" | bash -c "cat | $pipeline" || {
  echo "FAIL: real Device Caps filter missed true Video Capture node" >&2; exit 1
}

echo "All webcam-ctl tests passed successfully."
