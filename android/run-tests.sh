#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
TOOLS="${ANDROID_TOOLS_DIR:-../../wifi-ime-candidate/toolchain}"
mkdir -p out/unit-tests
java -jar "$TOOLS/ecj.jar" -8 -d out/unit-tests src/com/rizetngan/androidwificontrol/companion/WakeProtocol.java src/com/rizetngan/androidwificontrol/companion/WakeLease.java tests/WakeProtocolTest.java
java -cp out/unit-tests com.rizetngan.androidwificontrol.companion.WakeProtocolTest
python3 tests/verify_manifest.py
