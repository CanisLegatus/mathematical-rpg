#!/usr/bin/env bash
# Compute release policy from checked-out source and GitHub's push metadata.
set -euo pipefail

version() {
  sed -n 's/^config\/version="\([0-9.]*\)"$/\1/p'
}

current=$(version < project.godot)
[[ "$current" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || {
  echo "Expected a single stable X.Y.Z version in project.godot." >&2; exit 1;
}
android=$(sed -n 's/^version\/name="\([0-9.]*\)"$/\1/p' export_presets.cfg)
code=$(sed -n 's/^version\/code=\([0-9]*\)$/\1/p' export_presets.cfg)
[[ "$android" == "$current" && "$code" =~ ^[1-9][0-9]*$ ]] || {
  echo "Android version/name must match project.godot and version/code must be positive." >&2; exit 1;
}

publish=false
if [[ "${GITHUB_REF:-}" == refs/heads/main ]]; then
  case "${GITHUB_EVENT_NAME:-}" in
    workflow_dispatch)
      if [[ "${RELEASE_PUBLISH:-false}" == true ]]; then publish=true; fi
      ;;
    push)
      before="${RELEASE_BEFORE:-}"
      if [[ "$before" =~ ^[0-9a-f]{40}$ && ! "$before" =~ ^0+$ ]]; then
        pin=tools/release/android-preview-cert.sha256
        if git cat-file -e "$before:$pin" 2>/dev/null; then
          [[ "$(git show "$before:$pin")" == "$(cat "$pin")" ]] || {
            echo "Changing the Preview certificate would break installed updates." >&2; exit 1;
          }
        fi
        old=$(git show "$before:project.godot" | version)
        if [[ "$old" != "$current" ]]; then
          [[ "$old" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || exit 1
          [[ "$(printf '%s\n' "$old" "$current" | sort -V | tail -1)" == "$current" ]] || {
            echo "Version went backwards: $old -> $current." >&2; exit 1;
          }
          old_code=$(git show "$before:export_presets.cfg" | sed -n 's/^version\/code=\([0-9]*\)$/\1/p')
          [[ "$old_code" =~ ^[1-9][0-9]*$ && "$code" -gt "$old_code" ]] || {
            echo "Increase Android version/code when releasing a new version." >&2; exit 1;
          }
          publish=true
        fi
      fi
      ;;
  esac
fi
printf 'version=%s\npublish=%s\n' "$current" "$publish" | tee -a "${GITHUB_OUTPUT:-/dev/null}"
