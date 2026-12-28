#!/bin/bash
set -euo pipefail
native_root="$(cd "$(dirname "$0")/.." && pwd)"
project_root="$(cd "$native_root/.." && pwd)"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
"$native_root/scripts/update-icon.sh"
xcodebuild -project "$native_root/TikZDraw.xcodeproj" -scheme TikZDrawNative \
  -configuration Release -derivedDataPath "$native_root/build" -arch arm64 build
mkdir -p "$project_root/dist"
# ditto preserves framework symlinks and executable permissions.
ditto "$native_root/build/Build/Products/Release/TikZ Draw.app" "$project_root/dist/TikZ Draw Native.app"
codesign --verify --deep --strict "$project_root/dist/TikZ Draw Native.app"
printf 'Generated: %s\n' "$project_root/dist/TikZ Draw Native.app"
