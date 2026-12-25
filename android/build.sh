#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
TOOLCHAIN="${ANDROID_TOOLS_DIR:-../../wifi-ime-candidate/toolchain}"
BT="$TOOLCHAIN/build/android-16"; JAR="$TOOLCHAIN/platform/android-36/android.jar"
test -f "$JAR" || { echo "Set ANDROID_TOOLS_DIR"; exit 2; }
umask 077
: "${AWIC_SIGNING_KEY:?Set AWIC_SIGNING_KEY to the existing private PKCS12 signing key outside the public checkout}"
: "${AWIC_SIGNING_PASS_FILE:?Set AWIC_SIGNING_PASS_FILE to a protected local password file}"
: "${AWIC_SIGNING_ALIAS:?Set AWIC_SIGNING_ALIAS to the existing key alias}"
[[ -f "$AWIC_SIGNING_KEY" && -f "$AWIC_SIGNING_PASS_FILE" ]] || { echo "Signing configuration missing; refusing to generate a different key." >&2; exit 2; }
mkdir -p out/classes out/dex
find out/classes -name '*.class' -type f -delete
find out/dex -name '*.dex' -type f -delete
"$BT/aapt2" compile --dir res -o out/resources.zip
"$BT/aapt2" link -I "$JAR" --manifest AndroidManifest.xml -o out/unsigned.apk out/resources.zip
java -jar "$TOOLCHAIN/ecj.jar" -8 -encoding UTF-8 -classpath "$JAR" -d out/classes $(find src -name '*.java')
"$BT/d8" --min-api 28 --lib "$JAR" --output out/dex $(find out/classes -name '*.class')
(cd out/dex; zip -q ../unsigned.apk classes.dex)
"$BT/zipalign" -f 4 out/unsigned.apk out/aligned.apk
"$BT/apksigner" sign --ks "$AWIC_SIGNING_KEY" --ks-pass "file:$AWIC_SIGNING_PASS_FILE" --ks-key-alias "$AWIC_SIGNING_ALIAS" --out out/android-wifi-control-companion-3.0.0.apk out/aligned.apk
verify=$("$BT/apksigner" verify --verbose --print-certs out/android-wifi-control-companion-3.0.0.apk)
printf '%s\n' "$verify"
expected='915e699f26ef0cc357de8bcfcaeefe602e1e3201d9c680c67955ad741b40473a'
actual=$(printf '%s\n' "$verify" | sed -n 's/^Signer #1 certificate SHA-256 digest: //p')
[[ "$actual" = "$expected" ]] || { rm -f out/android-wifi-control-companion-3.0.0.apk; echo "Signing certificate does not match existing installations." >&2; exit 3; }
"$BT/aapt2" dump badging out/android-wifi-control-companion-3.0.0.apk | grep -E '^(package|sdkVersion|targetSdkVersion|launchable-activity|application-label):'
sha256sum out/android-wifi-control-companion-3.0.0.apk >out/SHA256SUMS.txt
cat out/SHA256SUMS.txt
