#!/bin/bash
set -euo pipefail
native_root="$(cd "$(dirname "$0")/.." && pwd)"
project_root="$(cd "$native_root/.." && pwd)"
source_png="$project_root/assets/native-icon.png"
iconset="$project_root/test-output/NativeAppIcon.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    pixels=$((size * scale))
    suffix=""
    if [[ "$scale" == 2 ]]; then suffix="@2x"; fi
    sips -z "$pixels" "$pixels" "$source_png" --out "$iconset/icon_${size}x${size}${suffix}.png" >/dev/null
  done
done
candidate="$project_root/test-output/NativeAppIcon.icns"
iconutil -c icns "$iconset" -o "$candidate"
if ! cmp -s "$candidate" "$native_root/Resources/AppIcon.icns"; then
  cp "$candidate" "$native_root/Resources/AppIcon.icns"
fi
