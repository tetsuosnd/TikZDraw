#!/bin/bash
set -euo pipefail
native_root="$(cd "$(dirname "$0")/.." && pwd)"
project_root="$(cd "$native_root/.." && pwd)"
applications_dir="${1:-$HOME/Applications}"
source_app="$project_root/dist/TikzDraw.app"
target_app="$applications_dir/TikzDraw.app"
legacy_app="$applications_dir/TikZ Draw Native.app"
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
for candidate in "$target_app" "$legacy_app"; do
  [[ -e "$candidate" ]] || continue
  target_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$candidate/Contents/Info.plist")
  if [[ "$target_id" != "$expected_id" ]]; then
    if [[ "$candidate" == "$legacy_app" ]]; then continue; fi
    printf 'Refusing to replace an unrelated app: %s\n' "$candidate" >&2
    exit 1
  fi
  executable=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$candidate/Contents/Info.plist")
  if pgrep -f "$candidate/Contents/MacOS/$executable" >/dev/null; then
    printf 'Quit TikzDraw before installing an update.\n' >&2
    exit 1
  fi
done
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
ditto "$source_app" "$staging_dir/TikzDraw.app"
codesign --verify --deep --strict "$staging_dir/TikzDraw.app"
if [[ -e "$target_app" ]]; then
  backup_app="$applications_dir/.TikzDraw.backup.$(date +%Y%m%d-%H%M%S).$$.app"
  mv "$target_app" "$backup_app"
fi
mv "$staging_dir/TikzDraw.app" "$target_app"
codesign --verify --deep --strict "$target_app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$target_app"
if [[ -e "$legacy_app" ]] && [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$legacy_app/Contents/Info.plist")" == "$expected_id" ]]; then
  legacy_backup="$applications_dir/.TikZ Draw Native.backup.$(date +%Y%m%d-%H%M%S).$$.app"
  mv "$legacy_app" "$legacy_backup"
  printf 'Previous app name: %s\n' "$legacy_backup"
fi
printf 'Installed: %s\n' "$target_app"
if [[ -n "$backup_app" ]]; then printf 'Previous app: %s\n' "$backup_app"; fi
