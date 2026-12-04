#!/usr/bin/env bash
# Local and CI build entry point. The debug Android key never leaves the temp directory.
set -euo pipefail
version="${1:?pass the version as X.Y.Z}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
[[ -n "${ANDROID_HOME:-}" && -n "${JAVA_HOME:-}" ]]
tool="$ANDROID_HOME/build-tools/35.0.1"
out="$(mkdir -p "${2:-dist}" && realpath "${2:-dist}")"
repo="$(git rev-parse --show-toplevel)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
umask 077

# Preserve all tracked source/resources and keep the preview package ID change
# out of the repo and away from the original Android app.
mkdir -p "$tmp/project" "$tmp/config/godot" "$tmp/cache" "$tmp/xdg-data/godot"
templates="${GODOT_TEMPLATES_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates}"
ln -s "$(realpath "$templates")" "$tmp/xdg-data/godot/export_templates"
export XDG_DATA_HOME="$tmp/xdg-data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
(cd "$repo" && git ls-files -z | tar --null -T - -cf -) | tar -xf - -C "$tmp/project"
project="$tmp/project"
preview_id="org.mathematicalrpg.explorationpreview.v${version//./_}"
sed -i "s|^package/unique_name=.*|package/unique_name=\"$preview_id\"|; s|^package/name=.*|package/name=\"MRPG Preview $version\"|" "$project/export_presets.cfg"

"$JAVA_HOME/bin/keytool" -genkeypair -noprompt -storetype PKCS12 \
  -keystore "$tmp/android-debug.keystore" -storepass android -keypass android \
  -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 3650 -dname "CN=MRPG CI Preview" >/dev/null
cat > "$tmp/config/godot/editor_settings-4.7.tres" <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/java_sdk_path = "$JAVA_HOME"
export/android/debug_keystore = "$tmp/android-debug.keystore"
export/android/debug_keystore_pass = "android"
EOF

godot --headless --editor --path "$project" --import
for suite in run camera_controls exploration_preview room_generation object_interaction ambient_cycles beaver_biome lumber_outcast_biomes; do
  godot --headless --path "$project" --script "tests/$suite.gd"
done
linux_archive="MathematicalRPG-$version-Linux-x86_64.zip"
android_apk="MathematicalRPG-$version-ExplorationPreview-debug.apk"
godot --headless --path "$project" --export-release Linux "$tmp/MathematicalRPG.x86_64"
"$tmp/MathematicalRPG.x86_64" --headless --quit-after 12
zip -jq "$out/$linux_archive" "$tmp/MathematicalRPG.x86_64" "$repo/LICENSE" \
  "$repo"/licenses/*.txt "$repo/assets/NOTO-LICENSE.txt"
unzip -tq "$out/$linux_archive"
godot --headless --path "$project" --export-debug Android "$out/$android_apk"
"$tool/apksigner" verify --verbose "$out/$android_apk"
"$tool/aapt" dump badging "$out/$android_apk" > "$tmp/badging.txt"
grep -Fq "name='$preview_id'" "$tmp/badging.txt"
grep -Fq "versionName='$version'" "$tmp/badging.txt"
grep -E "^sdkVersion: '24'|^native-code:" "$tmp/badging.txt"
unzip -tq "$out/$android_apk"
(cd "$out" && sha256sum "$linux_archive" "$android_apk" > SHA256SUMS && sha256sum -c SHA256SUMS)
