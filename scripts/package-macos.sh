#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
dist_dir="$repo_root/dist/macos-arm64"
app_dir="$dist_dir/Project Eye.app"
dmg_root="$dist_dir/dmg-root"
iconset_dir="$dist_dir/ProjectEye.iconset"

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

mkdir -p "$iconset_dir"
icon_source="$repo_root/src/Local/Project1.UI/Assets/Images/sunglasses.png"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$icon_source" --out "$iconset_dir/icon_${size}x${size}.png" >/dev/null
  double_size=$((size * 2))
  sips -z "$double_size" "$double_size" "$icon_source" --out "$iconset_dir/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset_dir" -o "$app_dir/Contents/Resources/ProjectEye.icns"

codesign --force --deep --sign - "$app_dir"

mkdir -p "$dmg_root"
cp -R "$app_dir" "$dmg_root/Project Eye.app"
ln -s /Applications "$dmg_root/Applications"

hdiutil create \
  -volname "Project Eye" \
  -srcfolder "$dmg_root" \
  -ov \
  -format UDZO \
  "$repo_root/dist/ProjectEye-macos-arm64.dmg"
