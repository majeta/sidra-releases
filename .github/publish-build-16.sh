#!/usr/bin/env bash
# Stops before publishing if any check fails. Leaves v1.8.0-15 in place.
set -euo pipefail
src='https://expo.dev/artifacts/eas/wovy7YgRORjSvbm6-zpKzWvQFP62ZPILWSLV7WdKx2E.apk'
echo "::add-mask::$src"
old_sha=842c9dc2d3b6da75e8b1d66eeee6e6455b590b61704d770b0933c36bfb753efa
cert=c8422ca38cc1f29b222513864cb50ad46a4739ed28f46e52d31d1ceafa6d3a4c
tools=$(ls -d "$ANDROID_HOME"/build-tools/*/ | sort -V | tail -1)
fail() { echo "STOP: $1"; exit 1; }
certs() { "$tools/apksigner" verify --print-certs "$1" | grep -oiE 'certificate SHA-256 digest: [0-9a-f]{64}' | awk '{print $NF}' | sort -u; }
field() { "$tools/aapt2" dump badging "$1" | head -1 | sed -nE "s/.* $2='([^']*)'.*/\1/p"; }

work=$(mktemp -d); mkdir "$work/old" "$work/new" "$work/live"
[ "$(gh api "repos/$GH_REPO/releases/latest" --jq .tag_name)" = v1.8.0-15 ] || fail 'the latest release is not v1.8.0-15'
gh release download v1.8.0-15 --pattern sidra.apk --dir "$work/old"
curl -fsSL --retry 3 -o "$work/new/sidra.apk" "$src" 2>/dev/null || fail 'download failed'

[ "$(sha256sum < "$work/old/sidra.apk" | cut -d' ' -f1)" = "$old_sha" ] || fail 'current file is not the expected one'
"$tools/apksigner" verify "$work/new/sidra.apk" >/dev/null || fail 'new file is not validly signed'
old_cert=$(certs "$work/old/sidra.apk"); new_cert=$(certs "$work/new/sidra.apk")
echo "cert old $old_cert"; echo "cert new $new_cert"
[ "$old_cert" = "$cert" ] && [ "$new_cert" = "$cert" ] || fail 'signature differs'
[ "$(field "$work/new/sidra.apk" name)" = com.sidra.app ] || fail 'package differs'
old_code=$(field "$work/old/sidra.apk" versionCode); new_code=$(field "$work/new/sidra.apk" versionCode)
echo "versionCode $old_code -> $new_code, versionName $(field "$work/new/sidra.apk" versionName)"
[ "$old_code" = 15 ] && [ "$new_code" = 16 ] || fail 'build number is not 16'
[ "$(field "$work/new/sidra.apk" versionName)" = 1.8.0 ] || fail 'version is not 1.8.0'

sha=$(sha256sum < "$work/new/sidra.apk" | cut -d' ' -f1)
echo "new sha256 $sha size $(stat -c %s "$work/new/sidra.apk")"
printf 'סִדְרָא 1.8.0 לאנדרואיד (build 16).\n\nSHA-256: `%s`\n' "$sha" > "$work/notes.md"
gh release create v1.8.0-16 "$work/new/sidra.apk" --target main --title 'סִדְרָא 1.8.0' --notes-file "$work/notes.md" --latest >/dev/null

curl -fsSL --retry 5 --retry-all-errors -o "$work/live/sidra.apk" "https://github.com/$GH_REPO/releases/latest/download/sidra.apk"
[ "$(sha256sum < "$work/live/sidra.apk" | cut -d' ' -f1)" = "$sha" ] || fail 'published, but the public link does not serve the new file yet'
echo 'DONE: public link serves build 16'
