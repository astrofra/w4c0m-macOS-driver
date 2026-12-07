# W4c0m

A small Swift driver for the **Wacom Intuos CTH-680 over USB** (`056a:0303`) on macOS.
It runs in user space using IOKit and Quartz, with no kernel extension, external
dependency or SIP changes.

## Features

- Absolute positioning, including hover, with display selection and aspect ratio control.
- Pen tip: left click. Side buttons: right click and middle click.
- Dragging, double-clicking and keyboard modifiers.
- Pen pressure and automatic switching between the tip and rear eraser.
- USB reconnection and automatic button release when the pen leaves range or disconnects.

Tested on Apple Silicon with macOS 14.1 and Photoshop 2022. Pressure-controlled
brush size, erasing and switching back to the pen have been confirmed in Photoshop.

## Install

Requires **macOS 13 or later** and Apple's Command Line Tools
(`xcode-select --install`). Full Xcode is not required.

From the repository folder:

```sh
./scripts/install-app.sh
open "$HOME/Applications/W4c0m.app"
```

In **System Settings → Privacy & Security**, allow W4c0m under:

1. **Accessibility** — move the pointer and send clicks.
2. **Input Monitoring** — read the tablet.

The app's **Set Up…** button opens the missing permission. Use **Restart App**
if macOS requests it, then **Start**. With permissions already granted, the
driver starts automatically.

Closing the window keeps the driver running in the menu bar. Use **Pause** or
**Quit W4c0m** to stop it, and **Show W4c0m** to reopen the window.
Quit the app before reinstalling. It does not start automatically at login.

## Photoshop

For pressure-controlled brush size, open **Brush Settings → Shape Dynamics**,
set **Control** to **Pen Pressure**, and set **Minimum Diameter** to **0%**.
For opacity, use **Transfer → Opacity Jitter → Control: Pen Pressure**.

Turn the pen over to erase, then return to the tip to draw again. This requires
a compatible pen with an electronic rear eraser. W4c0m sends native tablet events;
it does not change Photoshop preferences or send tool-switching shortcuts.

## Troubleshooting

- **Permissions enabled, but access denied:** remove W4c0m from the affected
  permission list, add `~/Applications/W4c0m.app` again, then restart the app.
  **Show App** reveals the installed copy in Finder.
- **No pen input:** check permissions, close other tablet drivers, reconnect
  the USB cable and move the pen near the tablet. Try **Pause**, then **Start**.
- **No pressure in Photoshop:** check the brush settings above, lift the pen
  out of range and bring it back. If needed, save your work and restart Photoshop
  while W4c0m is running.

## Build and test

```sh
./scripts/build-app.sh   # Build dist/W4c0m.app without installing it
./scripts/test.sh        # Run core and native event tests
```

Builds use an existing **Developer ID Application** certificate when available.
Set `W4C0M_SIGN_IDENTITY` to choose another signing identity. Otherwise, the build
uses an ad hoc signature, which may require granting permissions again after updates.

For command-line use:

```sh
./scripts/build.sh
.build/native/w4c0m --diagnose
.build/native/w4c0m --run
.build/native/w4c0m --raw --duration 10
.build/native/w4c0m --help
```

Pause or quit the app before a command-line run. **Ctrl-C** stops the driver.
`--diagnose` checks hardware and permissions; `--raw` reads pen packets without
moving the pointer. macOS may assign command-line permissions to Terminal instead
of W4c0m. Tests do not inject input or move the pointer.

## Limitations

USB CTH-680 only. Multitouch, tilt, tablet buttons and the wireless kit are not
supported. Display settings last for the current session. Other drawing apps
and Photoshop versions have not been verified.

See the [validation notes](docs/validation.md) (in French) for test results.

## References

- OpenTabletDriver: [CTH-680 configuration](https://github.com/OpenTabletDriver/OpenTabletDriver/blob/master/OpenTabletDriver.Configurations/Configurations/Wacom/CTH-680.json),
  [pen reports](https://github.com/OpenTabletDriver/OpenTabletDriver/blob/master/OpenTabletDriver.Configurations/Parsers/Wacom/Intuos/IntuosTabletReport.cs),
  [Adobe compatibility](https://github.com/OpenTabletDriver/OpenTabletDriver/pull/3761)
  and [proximity handling](https://github.com/OpenTabletDriver/OpenTabletDriver/pull/3764).
- [Linux Wacom driver](https://github.com/torvalds/linux/blob/v6.12/drivers/hid/wacom_wac.c): USB protocol reference.
- Apple: [IOHIDDevice](https://developer.apple.com/documentation/iokit/iohiddevice),
  [CGEvent](https://developer.apple.com/documentation/coregraphics/cgevent) and `IOKit/hidsystem/IOLLEvent.h`.
- [Adobe brush dynamics](https://helpx.adobe.com/photoshop/desktop/apply-painting-techniques/fill-objects-selections-layers/brush-dynamics-settings.html).
- [App icon](Resources/README.md): artwork and build notes.

Licensed under [GPL-3.0-or-later](LICENSE).
