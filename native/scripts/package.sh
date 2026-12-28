#!/bin/bash
set -euo pipefail
native_root="$(cd "$(dirname "$0")/.." && pwd)"
project_root="$(cd "$native_root/.." && pwd)"
"$native_root/scripts/build.sh"
app_path="$project_root/dist/TikZ Draw Native.app"
native_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app_path/Contents/Info.plist")
release_dir="$project_root/dist/native-release"
mkdir -p "$release_dir"
archive_name="TikZ-Draw-$native_version-macOS-arm64.zip"
ditto -c -k --sequesterRsrc --keepParent "$app_path" "$release_dir/$archive_name"
cd "$release_dir"
shasum -a 256 "$archive_name" > SHA256SUMS.txt
printf 'Packaged: %s\n' "$release_dir/$archive_name"
