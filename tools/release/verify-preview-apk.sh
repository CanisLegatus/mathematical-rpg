#!/usr/bin/env bash
# Release gate: check the stable preview's identity without accessing private keys.
set -euo pipefail
apk="${1:?pass an APK}"
version="${2:?pass X.Y.Z}"
code="${3:?pass Android versionCode}"
sdk="${ANDROID_HOME:?}/build-tools/35.0.1"
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
approved="$(tr -d '[:space:]' < "$repo/tools/release/android-preview-cert.sha256")"
[[ "$approved" =~ ^[0-9a-f]{64}$ ]]
verified="$("$sdk/apksigner" verify --print-certs "$apk")"
mapfile -t certs < <(sed -n 's/^Signer #[0-9]* certificate SHA-256 digest: //p' <<<"$verified")
if [[ "${#certs[@]}" != 1 || "${certs[0]:-}" != "$approved" ]]; then
  echo "Android signing certificate is not the pinned MRPG Preview certificate." >&2
  exit 1
fi
badging="$("$sdk/aapt" dump badging "$apk")"
grep -Fq "name='org.mathematicalrpg.explorationpreview' versionCode='$code' versionName='$version'" <<<"$badging"
grep -Fxq "sdkVersion:'24'" <<<"$badging"
grep -q "^native-code:" <<<"$badging"
if grep -q '^application-debuggable' <<<"$badging"; then
  echo "Expected a non-debuggable preview APK." >&2
  exit 1
fi
"$sdk/zipalign" -c -P 16 4 "$apk"
unzip -tq "$apk"
printf 'Verified stable Android Preview %s (%s); SHA-256 certificate %s\n' "$version" "$code" "$approved"
