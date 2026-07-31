#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
dist_dir="$repo_root/dist/macos-arm64"
app_dir="$dist_dir/Project Eye.app"

rm -rf "$dist_dir"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"

xcrun --sdk macosx swiftc \
  "$repo_root"/macos/ProjectEyeMac/*.swift \
  -parse-as-library \
  -O \
  -target arm64-apple-macos12.0 \
  -framework AppKit \
  -framework CoreGraphics \
  -framework ServiceManagement \
  -framework UserNotifications \
  -o "$app_dir/Contents/MacOS/ProjectEye"

cp "$repo_root/macos/Info.plist" "$app_dir/Contents/Info.plist"
"$app_dir/Contents/MacOS/ProjectEye" --self-test
codesign --force --deep --sign - "$app_dir"

hdiutil create \
  -volname "Project Eye" \
  -srcfolder "$app_dir" \
  -ov \
  -format UDZO \
  "$repo_root/dist/ProjectEye-macos-arm64.dmg"
