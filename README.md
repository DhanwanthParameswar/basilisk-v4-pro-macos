<p align="center"><img src="docs/icon.png" width="128" alt="Basilisk app icon"></p>

# Basilisk: native macOS control for the Razer Basilisk V4 Pro

Razer Synapse doesn't support the Basilisk V4 Pro on macOS. This repository contains:

1. **A native macOS app** (SwiftUI, macOS 27) that configures the mouse over USB, the HyperSpeed dongle, or Bluetooth.
2. **A full reverse-engineered spec** of the mouse: every command the firmware accepts, the packet format, all three
   transports, onboard memory, and a teardown of the firmware.

<p align="center"><img src="docs/overview.png" width="760" alt="Basilisk app showing the Overview pane with a live lighting preview"></p>

## The app

Everything Synapse does for this mouse on Windows, natively on the Mac:

- **Performance:** up to 5 DPI stages (100–50,000), polling rate 125 Hz–8 kHz (8 kHz via the HyperPolling dongle), lift-off distance.
- **Buttons:** remap all 13 buttons to mouse actions, DPI stages and clutch, profile switching, scroll modes or any
  keyboard shortcut (including system combos like ⌘⇧4, F13–F24 and presets such as Mission Control and Spotlight).
  A **Hypershift** layer gives every button a second action while a modifier button is held.
- **System Gestures:** optional app-side actions the mouse can't store itself: Mission Control, App Exposé, Show
  Desktop, Launchpad and switching Spaces.
- **Scroll wheel:** Tactile / Free-Spin / Precision, which modes the button cycles through, acceleration and Smart-Reel.
- **Lighting:** Static, Breathing, Spectrum, Wave and Reactive per zone (wheel, logo, underglow), brightness and idle
  dimming. The mouse artwork shows a **live preview** of what the LEDs are doing, animations included.
- **Onboard memory:** all 5 profile slots: switch, save, rename and delete, just like Synapse's On-Board Memory.
- **Power:** battery and charging, sleep timer, low-power threshold, battery in the menu bar.

Settings are stored **on the mouse**, so they work on any computer, even without the app running.

It's built to be light. Discovery is hot-plug driven with no polling, there's no helper daemon or kernel extension,
and it never asks for Input Monitoring. Only the optional System Gestures need Accessibility permission. Details:
[app/README.md](app/README.md).

<p align="center"><img src="docs/buttons.png" width="720" alt="Basilisk app showing the Buttons pane"></p>

### Download

Get **Basilisk.app** from the [latest release](https://github.com/DhanwanthParameswar/basilisk-v4-pro-macos/releases/latest)
(macOS 27, Apple silicon). It's signed and notarized: unzip, move it to Applications and open it.

### Build from source

Requires macOS 27 and Xcode 27 (Swift 6.4).

```bash
git clone https://github.com/DhanwanthParameswar/basilisk-v4-pro-macos.git
cd basilisk-v4-pro-macos/app && ./build_app.sh
open build/Basilisk.app
```

| Connection | What works |
|---|---|
| USB cable | Everything |
| HyperSpeed dongle | Everything |
| Bluetooth | Battery, firmware info, profiles; other settings are read-only (firmware limitation) |

If a virtual machine (Parallels, VMware) has the mouse attached, the app tells you to give it back to macOS.

## The spec

| Document | Contents |
|---|---|
| [PROTOCOL.md](PROTOCOL.md) | The 90-byte HID packet, every command class, verified writes, buttons, lighting, onboard memory, firmware/updater analysis |
| [DATASHEET.md](DATASHEET.md) | All 169 command ids the firmware implements, with Synapse names, sizes and evidence |
| [TRANSPORTS.md](TRANSPORTS.md) | USB, HyperSpeed dongle (async polling) and Bluetooth LE (vendor GATT service, framing) |
| [firmware/](firmware/) | Plaintext mouse and dongle images (nRF54LM20A, Zephyr), disassembly tooling, findings |
| [captures/](captures/) | Raw evidence: Synapse device code, HID sweeps, sniffer output |
| [probe/](probe/), [tools/](tools/) | macOS HID probes, Windows VM sniffing/sweep scripts, Bluetooth probe, artwork converter |
| [assets/mouse/](assets/mouse/) | The mouse artwork extracted from Synapse (vector SVG) |

### How it was mapped

Three independent sources, cross-checked against each other:

1. Read-only HID probes run directly from macOS.
2. Razer's own per-device JavaScript, pulled from Synapse running in a Windows VM.
3. Live sniffing. The mouse echoes its last command in its feature report, so a tight read loop captures what
   Synapse sends.

The firmware image confirmed and completed the list: its command router enumerates every class and id.

### Safety

Only read commands were sent blindly; writes were limited to commands already decoded. The firmware updater was
analyzed statically, never run, and the mouse was never flashed. The app sends no DFU or bootloader commands.

## Disclaimer

An independent project, not affiliated with or endorsed by Razer. "Razer", "Basilisk", "Synapse", "HyperSpeed" and
the Razer logo are trademarks of Razer Inc. The mouse artwork, firmware images and Synapse code excerpts in this
repository are Razer's, included for interoperability research. Use at your own risk.

Original code and documentation: [MIT License](LICENSE).
