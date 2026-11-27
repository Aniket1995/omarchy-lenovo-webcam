# Planning: Lenovo 300 FHD Webcam Studio Plugin

## Objective
Provide an Omarchy status bar widget and control panel specifically calibrated for the Lenovo 300 FHD Webcam (`17ef:4831`).

## Architecture
- **manifest.json**: Plugin metadata conforming to Omarchy schemaVersion 1.
- **Panel.qml**: Main bar widget and pop-up interface with live controls, presets, auto-calibration, and hardware power toggle.
- **WebcamSliderRow.qml**: Modular UI component for V4L2 adjustment sliders.
- **Model.js**: JSON parser for backend status.
- **bin/webcam-ctl**: Shell script interfacing with `v4l2-ctl`, `ffmpeg`, and USB sysfs power nodes.
- **assets/camera.svg**: Status bar icon.
- **tests/**: Test suite validating manifest integrity and controller functionality.

## Hardware Scope & Constraints
- Tailored for Sonix FHD DSP (`17ef:4831`).
- Specific control ranges:
  - Backlight Compensation: 0 - 6
  - Gamma: 72 - 260
  - Brightness: -40 - +40
  - Gain: 0 - 60
  - Contrast: 10 - 55
- File size limit: Under 500 lines per source file.
