#!/bin/bash
set -euo pipefail
native_root="$(cd "$(dirname "$0")/.." && pwd)"
project_root="$(cd "$native_root/.." && pwd)"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
swift test --package-path "$native_root"
"$native_root/scripts/build.sh"
"$project_root/dist/TikZ Draw Native.app/Contents/MacOS/TikZ Draw" \
  --self-test "$project_root/test-output/native-integration"
