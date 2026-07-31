#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
dmg_path="$repo_root/dist/ProjectEye-macos-arm64.dmg"
mount_point="$(mktemp -d)"
install_root="$(mktemp -d)"
device=""
app_pid=""

cleanup() {
  if [[ -n "$app_pid" ]] && kill -0 "$app_pid" 2>/dev/null; then
    kill "$app_pid" 2>/dev/null || true
    wait "$app_pid" 2>/dev/null || true
  fi
  if [[ -n "$device" ]]; then
    hdiutil detach "$device" -force -quiet || true
    device=""
  fi
  rmdir "$mount_point" 2>/dev/null || true
  rm -rf "$install_root" 2>/dev/null || true
}
trap cleanup EXIT

attach_output="$(hdiutil attach "$dmg_path" -nobrowse -readonly -mountpoint "$mount_point")"
device="$(printf '%s\n' "$attach_output" | awk '/Apple_HFS|Apple_APFS/ {print $1; exit}')"
if [[ -z "$device" ]]; then
  echo "Unable to determine mounted DMG device" >&2
  exit 1
fi

test -d "$mount_point/Project Eye.app"
test -L "$mount_point/Applications"
test "$(readlink "$mount_point/Applications")" = "/Applications"

installed_app="$install_root/Project Eye.app"
cp -R "$mount_point/Project Eye.app" "$installed_app"

plutil -lint "$installed_app/Contents/Info.plist"
codesign --verify --deep --strict "$installed_app"
file "$installed_app/Contents/MacOS/ProjectEye" | grep -q "arm64"

"$installed_app/Contents/MacOS/ProjectEye" >"$install_root/launch.log" 2>&1 &
app_pid=$!
sleep 5
if ! kill -0 "$app_pid" 2>/dev/null; then
  echo "Project Eye exited during launch smoke test" >&2
  sed -n '1,200p' "$install_root/launch.log" >&2
  exit 1
fi

kill "$app_pid"
wait "$app_pid" 2>/dev/null || true
app_pid=""
hdiutil detach "$device" -force -quiet || true
device=""
rmdir "$mount_point" 2>/dev/null || true
echo "Project Eye DMG layout and launch smoke test passed"
