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

echo "Testing mocked autotune (no temp files, thresholds, and fail-closed paths)..."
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

cat > "$MOCK_BIN/ffmpeg" <<'EOF'
#!/usr/bin/env bash
if [[ "${MOCK_FFMPEG_FAIL:-0}" == "1" ]]; then
  exit 1
fi
printf '\xff\xd8\xff\xd9'
EOF

cat > "$MOCK_BIN/magick" <<'EOF'
#!/usr/bin/env bash
cat >/dev/null
if [[ "${MOCK_MAGICK_FAIL:-0}" == "1" ]]; then
  exit 1
fi
printf '%s\n' "${MOCK_LUM:-50}"
EOF

chmod +x "$MOCK_BIN/v4l2-ctl" "$MOCK_BIN/ffmpeg" "$MOCK_BIN/magick"

if [[ -e /dev/video0 || -e /dev/video2 ]]; then
  # 1. Valid low luminance reading with XDG_RUNTIME_DIR unset creates zero temp files
  : > "$LOG_FILE"
  env -u XDG_RUNTIME_DIR TMPDIR="$TEST_TMP" PATH="$MOCK_BIN:$PATH" \
    MOCK_V4L2_LOG="$LOG_FILE" MOCK_LUM="15" "$BIN" autotune >/dev/null
  test -z "$(ls -A "$TEST_TMP")"
  grep -q 'brightness=14' "$LOG_FILE"

  # 2. Valid high luminance reading applies bright-scene preset
  : > "$LOG_FILE"
  env -u XDG_RUNTIME_DIR TMPDIR="$TEST_TMP" PATH="$MOCK_BIN:$PATH" \
    MOCK_V4L2_LOG="$LOG_FILE" MOCK_LUM="80" "$BIN" autotune >/dev/null
  test -z "$(ls -A "$TEST_TMP")"
  grep -q 'brightness=-6' "$LOG_FILE"

  # 3. ffmpeg failure fails closed with no v4l2 writes
  : > "$LOG_FILE"
  if env -u XDG_RUNTIME_DIR TMPDIR="$TEST_TMP" PATH="$MOCK_BIN:$PATH" \
    MOCK_V4L2_LOG="$LOG_FILE" MOCK_FFMPEG_FAIL="1" "$BIN" autotune >/dev/null 2>&1; then
    echo "FAIL: autotune should fail when ffmpeg fails" >&2
    exit 1
  fi
  ! grep -q -- '-c ' "$LOG_FILE"

  # 4. magick failure fails closed with no v4l2 writes
  : > "$LOG_FILE"
  if env -u XDG_RUNTIME_DIR TMPDIR="$TEST_TMP" PATH="$MOCK_BIN:$PATH" \
    MOCK_V4L2_LOG="$LOG_FILE" MOCK_MAGICK_FAIL="1" "$BIN" autotune >/dev/null 2>&1; then
    echo "FAIL: autotune should fail when magick fails" >&2
    exit 1
  fi
  ! grep -q -- '-c ' "$LOG_FILE"

  # 5. Non-numeric magick output fails closed with no v4l2 writes
  : > "$LOG_FILE"
  if env -u XDG_RUNTIME_DIR TMPDIR="$TEST_TMP" PATH="$MOCK_BIN:$PATH" \
    MOCK_V4L2_LOG="$LOG_FILE" MOCK_LUM="not-a-number" "$BIN" autotune >/dev/null 2>&1; then
    echo "FAIL: autotune should fail on invalid luminance output" >&2
    exit 1
  fi
  ! grep -q -- '-c ' "$LOG_FILE"
else
  echo "Skipping mocked v4l2 autotune checks (no /dev/video0 or /dev/video2 present)."
fi

echo "Testing mocked preset option..."
: > "$LOG_FILE"
env PATH="$MOCK_BIN:$PATH" MOCK_V4L2_LOG="$LOG_FILE" "$BIN" preset middle >/dev/null
if [[ -e /dev/video0 || -e /dev/video2 ]]; then
  grep -q 'gamma=135' "$LOG_FILE"
fi

echo "Testing static check: no pkexec sh -c or /tmp/webcam-studio paths..."
! grep -q 'pkexec sh -c' "$BIN"
! grep -q 'webcam-studio' "$BIN"

echo "All webcam-ctl tests passed successfully."
