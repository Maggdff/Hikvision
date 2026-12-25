#!/usr/bin/env bash
set -euo pipefail
umask 077
pin=15DAAC7CD186BC7EF20D0CBB60BA3626AE5BEE9FFB71040AB273FA58DB0B74D1
dir="$RUNNER_TEMP/voiceup-signing"
case "$1" in
  setup)
    : "${VOICEUP_RELEASE_P12:?Missing VOICEUP_RELEASE_P12}" "${VOICEUP_RELEASE_PASSWORD:?Missing VOICEUP_RELEASE_PASSWORD}"
    mkdir -p "$dir"
    printf '%s' "$VOICEUP_RELEASE_P12" | base64 -d > "$dir/release.p12"
    printf '%s' "$VOICEUP_RELEASE_PASSWORD" > "$dir/password"
    keytool -list -v -keystore "$dir/release.p12" -storetype PKCS12 \
      -storepass:env VOICEUP_RELEASE_PASSWORD > "$dir/info"
    grep -q 'PrivateKeyEntry' "$dir/info"
    tr -d ':' < "$dir/info" | grep -Fq "$pin"
    sed -n 's/^Alias name: //p' "$dir/info" > "$dir/alias"
    test "$(wc -l < "$dir/alias")" = 1
    # Flutter 3.27 generates a Groovy build file with a debug signing default.
    python3 - <<'PY'
from pathlib import Path
import re
p = Path('android/app/build.gradle')
s = p.read_text()
s, count = re.subn(r'signingConfig\s*=?\s*signingConfigs\.debug', 'signingConfig = signingConfigs.voiceup', s)
if count != 1 or 'buildTypes {' not in s:
    raise SystemExit('Unexpected Flutter signing template')
p.write_text(s.replace('buildTypes {', '''signingConfigs {
        voiceup {
            def dir = new File(System.getenv("RUNNER_TEMP"), "voiceup-signing")
            storeFile = new File(dir, "release.p12")
            storeType = "PKCS12"
            storePassword = new File(dir, "password").text
            keyAlias = new File(dir, "alias").text.trim()
            keyPassword = new File(dir, "password").text
        }
    }
    buildTypes {''', 1))
PY
    ;;
  verify)
    signer=$(find "$ANDROID_HOME/build-tools" -name apksigner -type f | sort -V | tail -1)
    for apk in release/VoiceUp-{arm64,universal}.apk; do
      "$signer" verify --print-certs "$apk" > "$dir/cert"
      actual=$(sed -n 's/^Signer #1 certificate SHA-256 digest: //p' "$dir/cert")
      test "${actual^^}" = "$pin"
    done
    jarsigner -verify release/VoiceUp.aab
    keytool -printcert -jarfile release/VoiceUp.aab > "$dir/bundle-cert"
    tr -d ':' < "$dir/bundle-cert" | grep -Fq "$pin"
    echo "Verified APK and AAB signing certificate SHA-256: $pin" >> "$GITHUB_STEP_SUMMARY"
    ;;
  *) exit 2 ;;
esac
