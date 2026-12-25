# Rebuild the Unicode IME server

Based on upstream Genymobile/scrcpy v5.0.1 (commit a60891aea193d92e7e5c3942700eca63f9d19a5f).
Apply SCRCPY-IME.patch to that source. The patch changes Controller: Unicode commits use a synchronous native PASTE event; temporary IME clipboard updates are not echoed to the PC. Ctrl+C/X/V without extra modifiers use Android native COPY/CUT/PASTE keycodes; other key combinations keep original Android event handling. Never paste stale clipboard text on a failed synchronization. No protocol or permissions changes.

With an installed Android SDK 36 and JDK, use the upstream release build:
```sh
git clone --branch v5.0.1 https://github.com/Genymobile/scrcpy.git
cd scrcpy
git apply /path/to/SCRCPY-IME.patch
./gradlew -p server assembleRelease
cp server/build/outputs/apk/release/server-release-unsigned.apk scrcpy-server-ime-5.0.1.jar
```

The candidate binary was compiled from exactly that upstream tree with the
patch using ECJ 3.42.0, Android SDK platform 36 r02, build-tools 36.0.0 (AIDL
and D8), generated BuildConfig.DEBUG=false and VERSION_NAME=5.0.1; the
dex archive contains only classes.dex and runs through scrcpy app_process.
Use only the verified scrcpy 5.0.1 client. The SHA-256 is pinned in the
PowerShell module and must be updated if rebuilding the binary.
Clipboard-based input requires Android 7+ and an app that accepts paste.
Do not enter sensitive information through this path. The PC clipboard is
not modified, but Android's clipboard is updated.
