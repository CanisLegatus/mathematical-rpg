#!/usr/bin/env bash
# Local and CI publishable build entry point. No fallback to a debug signer.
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

# Decode the protected CI secret to private files, then remove it from the
# environment so tests and Godot do not inherit signing material.
if [[ -z "${MRPG_PREVIEW_SIGNING_BUNDLE:-}" ]]; then
  echo 'Missing MRPG_PREVIEW_SIGNING_BUNDLE. Refusing to produce an incompatible Preview APK.' >&2
  exit 1
fi
printf '%s' "$MRPG_PREVIEW_SIGNING_BUNDLE" | env -u MRPG_PREVIEW_SIGNING_BUNDLE python3 -c '
import base64, json, pathlib, re, sys
target = pathlib.Path(sys.argv[1])
data = json.load(sys.stdin)
password = data["password"]
if not isinstance(password, str) or not re.fullmatch(r"[a-z0-9]{64}", password):
    raise SystemExit("Invalid Preview signing bundle password format.")
target.joinpath("preview.p12").write_bytes(base64.b64decode(data["keystore"], validate=True))
target.joinpath("preview.password").write_text(password + "\n")
target.joinpath("preview.key-password").write_text(password + "\n")
' "$tmp"
unset MRPG_PREVIEW_SIGNING_BUNDLE

# Preserve all tracked source/resources. Override package and unsigned export
# only in the copy; the existing main app never shares the Preview identity.
mkdir -p "$tmp/project" "$tmp/config/godot" "$tmp/cache" "$tmp/xdg-data/godot"
templates="${GODOT_TEMPLATES_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates}"
ln -s "$(realpath "$templates")" "$tmp/xdg-data/godot/export_templates"
export XDG_DATA_HOME="$tmp/xdg-data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
(cd "$repo" && git ls-files -z | tar --null -T - -cf -) | tar -xf - -C "$tmp/project"
project="$tmp/project"
sed -i 's|^package/unique_name=.*|package/unique_name="org.mathematicalrpg.explorationpreview"|; s|^package/name=.*|package/name="MRPG Preview"|; s|^package/signed=.*|package/signed=false|' "$project/export_presets.cfg"
code="$(sed -n 's/^version\/code=\([0-9]*\)$/\1/p' "$project/export_presets.cfg")"
[[ "$code" =~ ^[1-9][0-9]*$ ]]

cat > "$tmp/config/godot/editor_settings-4.7.tres" <<SETTINGS
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/java_sdk_path = "$JAVA_HOME"
SETTINGS

godot --headless --editor --path "$project" --import
for suite in run camera_controls exploration_preview diagonal_movement world_expedition atlas_integration room_generation object_interaction ambient_cycles beaver_biome lumber_outcast_biomes door_mechanics wait_turn sector_layouts field_fog physical_attacks npc_traits field_aggro outpost_field outpost_field_ui outpost_foe_combat outpost_foe_combat_ui npc_battle npc_battle_fx npc_spell_rally professor_duel professor_integration professor_feedback professor_player_focus professor_idle shield_skeleton_duel shield_skeleton_integration shield_skeleton_group woodcut_characters battle_initiative crowd_arena force_release field_standoff skeleton_patrols rest_wounds patrol_rest_integration autorun_threat_stop field_inventory inventory_panel outpost_bone_rig resident_actions combat_medkit mentor_home knowledge_cycle character_sheet knowledge_spells spellbook_sheet spell_fx_render outpost_population outpost_dialogue outpost_neutral_art outpost_neutral_integration outpost_wards outpost_reactions outpost_neutral_motion allied_formation heavy_impact combat_stature engraved_arena combat_spell_swipe engraved_expedition engraved_atlas_practice engraved_story_smoke outpost_district_generation district_npc_routines atlas_district_card district_npc_generated; do
  godot --headless --path "$project" --script "tests/$suite.gd"
done
linux_archive="MathematicalRPG-$version-Linux-x86_64.zip"
android_apk="MathematicalRPG-$version-Preview.apk"
godot --headless --path "$project" --export-release Linux "$tmp/MathematicalRPG.x86_64"
"$tmp/MathematicalRPG.x86_64" --headless --quit-after 12
zip -jq "$out/$linux_archive" "$tmp/MathematicalRPG.x86_64" "$repo/LICENSE" \
  "$repo"/licenses/*.txt "$repo/assets/NOTO-LICENSE.txt"
unzip -tq "$out/$linux_archive"
godot --headless --path "$project" --export-release Android "$tmp/unsigned.apk"
"$tool/zipalign" -P 16 -f 4 "$tmp/unsigned.apk" "$tmp/aligned.apk"
"$tool/apksigner" sign --ks "$tmp/preview.p12" --ks-key-alias mrpg-preview \
  --ks-pass "file:$tmp/preview.password" --key-pass "file:$tmp/preview.key-password" \
  --v4-signing-enabled false --out "$tmp/preview.apk" "$tmp/aligned.apk"
bash "$repo/tools/release/verify-preview-apk.sh" "$tmp/preview.apk" "$version" "$code"
mv -- "$tmp/preview.apk" "$out/$android_apk"
(cd "$out" && sha256sum "$linux_archive" "$android_apk" > SHA256SUMS && sha256sum -c SHA256SUMS)
