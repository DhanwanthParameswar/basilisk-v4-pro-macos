<p align="center"><img src="docs/icon.png" width="128" alt="Basilisk app icon"></p>

# Basilisk for macOS

A native Mac app for the Razer Basilisk V4 Pro. Razer Synapse doesn't support this mouse on macOS, so I
reverse engineered it and wrote my own.

<p align="center">
  <a href="https://github.com/DhanwanthParameswar/basilisk-v4-pro-macos/releases/latest/download/Basilisk.zip"><img src="https://img.shields.io/badge/Download_for_Mac-Basilisk.zip-2ea44f?style=for-the-badge&logo=apple&logoColor=white" height="44" alt="Download for Mac"></a>
  <br>
  <sub>macOS 27 · Apple silicon · signed and notarized · <a href="https://github.com/DhanwanthParameswar/basilisk-v4-pro-macos/releases/latest">release notes</a></sub>
</p>

The repo has two parts:

1. **The app.** SwiftUI, macOS 27. Works over the USB cable, the HyperSpeed dongle or Bluetooth.
2. **The protocol spec.** Every command the firmware accepts, the packet format, all three transports,
   onboard memory, and notes from taking the firmware apart.

<p align="center"><img src="docs/overview-v1.3.1.png" width="760" alt="Overview pane with the mouse preview, DPI, battery and quick settings"></p>

## What the app does

- **DPI and polling.** Up to 5 DPI stages (100 to 50,000), polling from 125 Hz to 8 kHz (8 kHz needs the
  HyperPolling dongle), lift-off distance.
- **Buttons.** Remap all 13 buttons to clicks, DPI stages, clutch, profile switching, scroll modes or any
  keyboard shortcut, including system ones like ⌘⇧4 and F13 to F24. There's a Hypershift layer too, so
  every button can do a second thing while you hold a modifier button.
- **System gestures.** Mission Control, App Exposé, Show Desktop, Launchpad and switching Spaces. The mouse
  can't store these itself, so the app handles them (needs Accessibility permission).
- **Scroll wheel.** Tactile, Free-Spin or Precision, which modes the wheel button cycles through,
  acceleration and Smart-Reel.
- **Lighting.** Static, Breathing, Spectrum, Wave and Reactive for each zone (wheel, logo, underglow),
  brightness and idle dimming. The mouse picture in the app shows what the LEDs are doing, animations
  included.
- **Onboard profiles.** All 5 slots: switch, save, rename, delete.
- **Battery and power.** Charge level, sleep timer, low-power threshold, and battery in the menu bar.
- **Updates.** The app checks GitHub for new versions and can install them itself. It only installs builds
  signed with the same developer certificate.

Settings are saved on the mouse, so they stick on any computer, even when the app isn't running.

The app is light on resources. No background daemon, no kernel extension, no polling for devices, and it
doesn't ask for Input Monitoring. More detail in [app/README.md](app/README.md).

<table>
  <tr>
    <td><img src="docs/buttons-v1.3.1.png" alt="Buttons pane"></td>
    <td><img src="docs/lighting-v1.3.1.png" alt="Lighting pane"></td>
  </tr>
  <tr>
    <td><img src="docs/performance-v1.3.1.png" alt="Performance pane with DPI stages"></td>
    <td valign="middle">
      Buttons, lighting and DPI stages. Click a part of the mouse picture to jump to that button or
      lighting zone.
    </td>
  </tr>
</table>

## Download

Grab **Basilisk.zip** from the [latest release](https://github.com/DhanwanthParameswar/basilisk-v4-pro-macos/releases/latest).
Needs macOS 27 on Apple silicon. It's signed and notarized, so just unzip it, drag it to Applications and
open it.

| Connection | What works |
|---|---|
| USB cable | Everything |
| HyperSpeed dongle | Everything |
| Bluetooth | Battery, firmware info and profiles. Other settings are read-only over Bluetooth (a firmware limitation) |

If Parallels or VMware has grabbed the mouse, the app will tell you to hand it back to macOS.

### Building it yourself

You need macOS 27 and Xcode 27 (Swift 6.4).

```bash
git clone https://github.com/DhanwanthParameswar/basilisk-v4-pro-macos.git
cd basilisk-v4-pro-macos/app && ./build_app.sh
open build/Basilisk.app
```

## The spec

| File | What's in it |
|---|---|
| [PROTOCOL.md](PROTOCOL.md) | The 90-byte HID packet, every command class, verified writes, buttons, lighting, onboard memory, firmware and updater notes |
| [DATASHEET.md](DATASHEET.md) | All 169 command ids the firmware implements, with Synapse names, sizes and evidence |
| [TRANSPORTS.md](TRANSPORTS.md) | USB, the HyperSpeed dongle (async polling) and Bluetooth LE (vendor GATT service, framing) |
| [firmware/](firmware/) | Plaintext mouse and dongle images (nRF54LM20A, Zephyr), disassembly tooling, findings |
| [captures/](captures/) | Raw evidence: Synapse device code, HID sweeps, sniffer output |
| [probe/](probe/), [tools/](tools/) | macOS HID probes, Windows VM sniffing and sweep scripts, Bluetooth probe, artwork converter |
| [assets/mouse/](assets/mouse/) | The mouse artwork pulled from Synapse (SVG) |

### How I mapped it

I used three sources and checked them against each other:

1. Read-only HID probes from macOS.
2. Razer's own JavaScript for this mouse, pulled out of Synapse running in a Windows VM.
3. Sniffing Synapse live. The mouse echoes the last command it got in its feature report, so reading it in a
   tight loop shows what Synapse sends.

The firmware image filled in the rest, since its command router lists every class and id.

### Safety

Unknown commands were only ever read, never written. Writes were limited to commands I'd already decoded.
I looked at the firmware updater statically and never ran it, and the mouse was never flashed. The app
doesn't send any DFU or bootloader commands.

## Disclaimer

This is an independent project. It isn't affiliated with or endorsed by Razer. "Razer", "Basilisk", "Synapse",
"HyperSpeed" and the Razer logo are trademarks of Razer Inc. The mouse artwork, firmware images and Synapse
code excerpts here belong to Razer and are included for interoperability research. Use at your own risk.

My own code and docs are under the [MIT License](LICENSE).
