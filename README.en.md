<div align="center">

# Android WiFi Control

**Effortlessly control Android phones and tablets from your Windows PC**

Wireless pairing · Device discovery · Multiple devices · scrcpy control

[![Release](https://img.shields.io/github/v/release/rizetngan/android-wifi-control?label=release)](https://github.com/rizetngan/android-wifi-control/releases/latest) [![License: MPL-2.0](https://img.shields.io/badge/License-MPL--2.0-blue.svg)](LICENSE)

[简体中文](README.md) · English

[Features](#features) · [Download](#download) · [PowerShell](#powershell-installation) · [Agent](#agent-installation) · [Usage](#usage)

</div>

<p align="center"><img src="docs/media/control-overview.svg" width="100%" alt="Windows computer controlling Android devices through ADB and scrcpy"></p>

<p align="center"><img src="docs/media/windows-device-manager.png" width="88%" alt="Actual v2.0.0 Windows UI with an authorized Honor tablet"><br><sub>Live WPF UI, Honor V8 Pro / Android 14, TLS connected; identifiers masked.</sub></p>

Android WiFi Control is maintained by [rizetngan](https://github.com/rizetngan). It uses ADB and official scrcpy to let a Windows PC control Android phones and tablets over Wi-Fi or USB, with screen mirroring, mouse and keyboard input, simplified pairing and reconnection.

## 2.1.0 — controls beside the mirrored window

<p align="center"><img src="docs/media/scrcpy-toolbar-overview-v2.1.svg" width="100%" alt="Illustration of the attached control toolbar"><br><sub>Layout illustration, not an actual Android lock-screen capture.</sub></p>

<img src="docs/media/scrcpy-toolbar-v2.1.png" width="60" align="right" alt="Actual WPF toolbar render">

- **Wake / unlock:** wakes the device and requests the normal Android keyguard flow. Enter device credentials when required.
- **Keyboard:** defaults to UHID physical keyboard input; switch to SDK compatibility mode by restarting the current mirrored session.
- **Power:** toggles the device screen.
- **Back:** sends Android's Back action.

The toolbar tracks window movement and resizing, collapses after about two seconds away from the pointer, and hides when minimized or another app is active. It uses a non-activating window to avoid stealing keyboard focus. Official scrcpy remains unchanged.

Tested on Honor V8 Pro / Android 14, including user acceptance and toolbar integration regression checks. Other OEMs still need validation.

## Features

- View authorized USB and Wi-Fi devices and their model and Android version.
- Pair wirelessly using the device's pairing address and six-digit code.
- Discover mDNS services and deduplicate device transports.
- Save multiple devices and attempt matching TLS reconnections while the window is open.
- Launch scrcpy by double-clicking an online device. Settings remain local.

## Why Android WiFi Control?

It builds on scrcpy rather than replacing its mirroring engine. The added value is a Windows GUI for pairing, saved devices, discovery, deduplication and connection checks.

| Approach | Best for | Trade-off |
| --- | --- | --- |
| Android WiFi Control | Local Windows-to-Android control with saved devices and TLS recovery attempts | Requires ADB authorization and external scrcpy; no WAN remote service |
| [scrcpy / ADB](https://github.com/Genymobile/scrcpy) | Flexible, high-performance mirroring and command-line workflows | Users may assemble their own device management scripts |
| [Phone Link](https://support.microsoft.com/en-us/windows/apps/phonelink/setting-up-and-using-phone-screen-in-the-phone-link) | Windows and phone integration | Phone screen is restricted to supported devices and markets |
| [AirDroid Cast](https://www.airdroid.com/guide/cast/) | Cross-platform casting and remote access | Some control and remote features require a paid plan |

No project account or cloud relay is required for normal local control. Mirroring quality and latency are inherited from scrcpy, not independently improved by this launcher.

## Download

**v2.1.0 — official Windows release**

[Windows ZIP](https://github.com/rizetngan/android-wifi-control/releases/download/v2.2.0/Android-WiFi-Control-v2.2.0-Windows.zip) · [Release notes](https://github.com/rizetngan/android-wifi-control/releases/tag/v2.2.0) · [SHA256SUMS](https://github.com/rizetngan/android-wifi-control/releases/download/v2.2.0/SHA256SUMS.txt)

This is a PowerShell/WPF launcher package, not a standalone EXE. Download [official scrcpy](https://github.com/Genymobile/scrcpy/releases) separately, extract both packages, launch `Start-AndroidControl.bat`, and select the directory containing adb.exe and scrcpy.exe.

## PowerShell installation

```powershell
$script = Join-Path $env:TEMP 'install-android-wifi-control.ps1'
Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/rizetngan/android-wifi-control/main/scripts/install-windows.ps1' -OutFile $script
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script
```

The installer fetches the latest stable release, checks SHA-256, installs to `%LOCALAPPDATA%\Programs\AndroidWiFiControl`, preserves local settings and creates a desktop shortcut. Close the app before updating. Append `-DownloadOnly` to verify the download without installing. scrcpy is required separately.

## Agent installation

```text
Install Android WiFi Control on my Windows computer:
https://github.com/rizetngan/android-wifi-control
Use only the official stable release ZIP and SHA256SUMS.txt. Verify the hash,
preserve existing local settings, create the desktop shortcut, and install
official scrcpy separately if needed. Guide me through device-side debugging
authorization and pairing. Verify discovery and launch. Do not upload pairing
codes, ADB keys or local settings, or expose ADB to the public internet.
```

## Usage

For Android 11+, enable Wireless debugging on a trusted local network. Enter the pairing endpoint and code, then pair. Wait for discovery or enter the separate connection endpoint. Select the online device and open control. For USB, connect the cable and authorize debugging on the device.

## Compatibility and verification

scrcpy supports Android 5+; Android 11+ supports native TLS wireless debugging. Older Android devices require USB or an explicitly configured legacy TCP connection. OEM-specific permissions and background behavior vary. Honor V8 Pro (Android 14) has been tested for live discovery, metadata, WPF loading, refresh and deduplication. Other brands, first-time pairing, USB on older Android and long-idle recovery require further validation.

TLS recovery runs only while the app is open and cannot replace device authorization or re-enable disabled debugging. Legacy TCP ADB is not TLS encrypted; use it only on trusted networks. The original Honor-specific setup is preserved in [v1.0.0](https://github.com/rizetngan/android-wifi-control/tree/v1.0.0).

## Development

Windows PowerShell 5.1 / WPF. Run `tests/Test-Core.ps1` for parser tests and `Android-WiFi-Control.ps1 -SmokeTest` in an STA PowerShell session.

## Credits

[Genymobile/scrcpy](https://github.com/Genymobile/scrcpy), [Android ADB](https://developer.android.com/tools/adb), [Wireless ADB Keeper](https://github.com/MBanucu/wireless-adb-keeper), Termux, Termux:Boot and Shizuku. Third-party tools are installed separately under their own terms. This is an independent project.

[Report an issue](https://github.com/rizetngan/android-wifi-control/issues)


## License

First-party source code is licensed under [MPL-2.0](LICENSE). Original documentation text and explanatory diagrams are licensed under [CC BY 4.0](CONTENT-LICENSE). Device screenshots, product marks and third-party materials are excluded. scrcpy and Android SDK Platform-Tools are downloaded separately by the user and remain under their upstream terms; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

This license applies to the current source revision and does not retroactively license earlier tags or archives that did not include a license.

> **Update-enabled v2.2.0**: automatic release checks at startup and every six hours; confirm updates using the platform-specific flow.
