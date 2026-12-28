#!/bin/bash
set -euo pipefail
native_root="$(cd "$(dirname "$0")/.." && pwd)"
project_root="$(cd "$native_root/.." && pwd)"
applications_dir="${1:-/Applications}"
source_app="$project_root/dist/TikZ Draw Native.app"
target_app="$applications_dir/TikZ Draw Native.app"
expected_id=jp.tetsuosnd.tikzdraw.native

if [[ ! -d "$source_app" ]]; then
  printf 'Build the app first: make build\n' >&2
  exit 1
fi
codesign --verify --deep --strict "$source_app"
source_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$source_app/Contents/Info.plist")
if [[ "$source_id" != "$expected_id" ]]; then
  printf 'Unexpected source bundle identifier: %s\n' "$source_id" >&2
  exit 1
fi
if [[ -e "$target_app" ]]; then
  target_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$target_app/Contents/Info.plist")
  if [[ "$target_id" != "$expected_id" ]]; then
    printf 'Refusing to replace an unrelated app: %s\n' "$target_app" >&2
    exit 1
  fi
  if pgrep -f "$target_app/Contents/MacOS/TikZ Draw" >/dev/null; then
    printf 'Quit TikZ Draw Native before installing an update.\n' >&2
    exit 1
  fi
fi
mkdir -p "$applications_dir"
staging_dir=$(mktemp -d "$applications_dir/.tikzdraw-install.XXXXXX")
backup_app=""
cleanup() {
  install_status=$?
  if [[ "$install_status" != 0 && -n "$backup_app" && ! -e "$target_app" ]]; then
    mv "$backup_app" "$target_app"
  fi
  rm -rf "$staging_dir"
  exit "$install_status"
}
trap cleanup EXIT
ditto "$source_app" "$staging_dir/TikZ Draw Native.app"
codesign --verify --deep --strict "$staging_dir/TikZ Draw Native.app"
if [[ -e "$target_app" ]]; then
  backup_app="$applications_dir/.TikZ Draw Native.backup.$(date +%Y%m%d-%H%M%S).$$.app"
  mv "$target_app" "$backup_app"
fi
mv "$staging_dir/TikZ Draw Native.app" "$target_app"
codesign --verify --deep --strict "$target_app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$target_app"
printf 'Installed: %s\n' "$target_app"
if [[ -n "$backup_app" ]]; then printf 'Previous app: %s\n' "$backup_app"; fi
