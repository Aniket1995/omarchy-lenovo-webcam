# Lenovo 300 FHD Webcam Studio for Omarchy

An Omarchy Shell bar widget and pop-up control panel for the **Lenovo 300 FHD Webcam** (`17ef:4831`).

Provides real-time exposure adjustments, backlight compensation tuning, one-click lighting presets, automatic luminance calibration, and an interactive USB hardware power toggle for privacy.

![Lenovo Webcam Studio Preview](preview.png)

---

## Hardware Compatibility & Scope

> **Important Notice on Hardware Compatibility**  
> This plugin is tailored specifically for the **Lenovo 300 FHD Webcam** (`USB ID: 17ef:4831`, Sonix UVC ISP).

The controls, presets, and power scripts are engineered around the exact characteristics of this hardware:
- **Backlight Compensation (0 to 6):** Custom scale used by the Sonix DSP to balance strong background lighting.
- **Gamma Curve (72 to 260):** Calibrated range to lift heavy shadows on backlit subjects without blowing out highlights.
- **Brightness (-40 to +40) & Gain (0 to 60):** Fine-grained ranges matching the sensor registers.
- **Hardware USB Power Toggle:** Binds directly to the USB device authorization interface for vendor `17ef` / product `4831`.

*Note: Generic webcams or other brands (such as Logitech or Realtek) utilize different register ranges and may not expose the same V4L2 controls.*

---

## Features

- **Hardware Privacy Toggle:** Turn the webcam USB connection on or off on demand via kernel sysfs (`authorized` toggle), preventing idle power draw and physical camera snooping.
- **Lighting Presets:**
  - `Balanced (Middle)`: Ideal everyday settings (`backlight=4`, `gamma=135`, `brightness=+8`, `gain=8`).
  - `Daylight (Backlit)`: Aggressive shadow compensation for bright window backgrounds (`backlight=6`, `gamma=180`, `brightness=+20`, `gain=20`).
  - `Night (Low Light)`: Boosts sensor gain for dim environments (`gain=35`, `gamma=140`).
  - `Factory Reset`: Restores the webcam default factory values.
- **Auto-Calibrate Exposure:** Samples a single MJPEG frame via FFmpeg and calculates center-frame luminance with ImageMagick to automatically dial in balanced lighting.
- **High-Contrast Dark Theme:** Pure white typography and styled sliders designed for maximum readability across all Omarchy color schemes.
- **IPC Support:** Toggle or summon the panel programmatically using `omarchy-shell io.github.aniket1995.lenovo-webcam toggle`.

---

## Installation

Install using the Omarchy plugin CLI:

```bash
omarchy plugin add https://github.com/Aniket1995/omarchy-lenovo-webcam.git --enable
```

Then reload the shell:

```bash
omarchy restart shell
```

---

## Dependencies

- `v4l-utils` (provides `v4l2-ctl` for hardware register control)
- `ffmpeg` (used for auto-calibration frame sampling)
- `imagemagick` (optional, used for luminance calculations during auto-calibration)

Install via pacman if needed:

```bash
sudo pacman -S --needed v4l-utils ffmpeg imagemagick
```

---

## Optional: Passwordless Camera On/Off Toggle (Group-Scoped)

To allow your desktop user to toggle USB authorization without granting every local account write access (`0666`), create a dedicated `webcam` group and restrict the sysfs `authorized` node to `0660`:

```bash
sudo groupadd -f webcam
sudo usermod -aG webcam "$USER"
```

Log out and back in (or reboot) for group membership to take effect, then add the udev rule:

```bash
printf 'ACTION=="add|change", SUBSYSTEM=="usb", ATTRS{idVendor}=="17ef", ATTRS{idProduct}=="4831", RUN+="/usr/bin/chgrp webcam /sys$env{DEVPATH}/authorized", RUN+="/usr/bin/chmod 0660 /sys$env{DEVPATH}/authorized"\n' | sudo tee /etc/udev/rules.d/99-lenovo-webcam.rules
sudo udevadm control --reload-rules && sudo udevadm trigger
```

To remove the permission rule and revert to root-only access:

```bash
sudo rm -f /etc/udev/rules.d/99-lenovo-webcam.rules
sudo udevadm control --reload-rules && sudo udevadm trigger
sudo gpasswd -d "$USER" webcam
sudo groupdel webcam
```

---

## Uninstallation

To remove the plugin:

```bash
omarchy plugin remove io.github.aniket1995.lenovo-webcam
```

---

## License

This project is released under the MIT License.
