# Tasks: Lenovo 300 FHD Webcam Studio Plugin

**Date:** 2026-11-27  
**Status:** Completed  

## Tasks

- [x] **Task 1: Core Plugin Architecture**
  - [x] Implement `manifest.json` with ID `io.github.aniket1995.lenovo-webcam`.
  - [x] Implement `Panel.qml` with high-contrast text and interactive power toggle.
  - [x] Implement modular `WebcamSliderRow.qml`.
  - [x] Implement `bin/webcam-ctl` with device discovery and sysfs toggle.
  - [x] Implement `Model.js` for status handling.

- [x] **Task 2: Assets & Testing**
  - [x] Add `assets/camera.svg` vector icon.
  - [x] Generate `preview.png` visual preview.
  - [x] Add automated test suite in `tests/`.

- [x] **Task 3: Documentation & Publishing**
  - [x] Write `README.md` with detailed hardware specifics and installation instructions.
  - [x] Add license file.
  - [x] Publish repository to GitHub (`Aniket1995/omarchy-lenovo-webcam`).
  - [x] Submit plugin to Omarchy Marketplace (Issue #16057).

## Discovered During Work (2026-12-25)

- [x] Replace temp-file auto-calibration in `bin/webcam-ctl` with an in-memory `ffmpeg | magick` pipe (zero `/tmp` or `$XDG_RUNTIME_DIR` files created), validate numeric luminance output, and fail closed on capture/analysis errors.
- [x] Harden `set_control` with strict allowlist/integer validation and replace `pkexec sh -c` in `set_power` with validated sysfs path + `pkexec tee`.
- [x] Add regression tests covering temp-file-free `autotune`, error paths, and `set_control` validation in `tests/test_webcam_ctl.sh`.
- [x] Run test suite and `omarchy plugin validate`, push to `main`, and request reopen of Marketplace issue `#16057`.
- [x] Qualify bare `Color.*` references as `Commons.Color.*` in `Panel.qml` and `WebcamSliderRow.qml` for Qt 6.12 / Omarchy 4.5–4.6+ compatibility (`compat-check.js` returns `[]`).
