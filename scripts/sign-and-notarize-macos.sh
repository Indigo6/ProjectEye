#!/usr/bin/env bash
set -euo pipefail

required=(MACOS_CERTIFICATE_P12_BASE64 MACOS_CERTIFICATE_PASSWORD MACOS_SIGNING_IDENTITY APPLE_ID APPLE_TEAM_ID APPLE_APP_SPECIFIC_PASSWORD)
configured=0
for name in "${required[@]}"; do
  if [[ -n "${!name:-}" ]]; then configured=$((configured + 1)); fi
done
if [[ "$configured" == 0 ]]; then
  echo "::warning::No Developer ID credentials configured. This is an ad-hoc signed build; macOS will require Open Anyway."
  if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    echo 'macOS package: **ad-hoc signed, not notarized**. First launch requires Privacy & Security → Open Anyway.' >> "$GITHUB_STEP_SUMMARY"
  fi
  exit 0
fi
for name in "${required[@]}"; do
  if [[ -z "${!name:-}" ]]; then
    echo "::error::Missing signing credential: $name"
    exit 1
  fi
done

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
app_dir="$repo_root/dist/macos-arm64/Project Eye.app"
dmg_root="$repo_root/dist/macos-arm64/dmg-root"
dmg_path="$repo_root/dist/ProjectEye-macos-arm64.dmg"
temporary="$(mktemp -d)"
keychain="$temporary/signing.keychain-db"
keychain_password="$(openssl rand -hex 32)"
cleanup() {
  security delete-keychain "$keychain" >/dev/null 2>&1 || true
  rm -rf "$temporary"
}
trap cleanup EXIT

printf '%s' "$MACOS_CERTIFICATE_P12_BASE64" | base64 --decode > "$temporary/certificate.p12"
security create-keychain -p "$keychain_password" "$keychain"
security set-keychain-settings -lut 21600 "$keychain"
security unlock-keychain -p "$keychain_password" "$keychain"
security import "$temporary/certificate.p12" -k "$keychain" -P "$MACOS_CERTIFICATE_PASSWORD" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$keychain_password" "$keychain" >/dev/null

codesign --force --options runtime --timestamp --keychain "$keychain" --sign "$MACOS_SIGNING_IDENTITY" "$app_dir"
codesign --verify --deep --strict "$app_dir"
# Notarize and staple the app itself so it can be verified offline after copying.
ditto -c -k --keepParent "$app_dir" "$temporary/ProjectEye.zip"
xcrun notarytool submit "$temporary/ProjectEye.zip" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" \
  --password "$APPLE_APP_SPECIFIC_PASSWORD" --wait --output-format json > "$temporary/app-result.json"
if [[ "$(plutil -extract status raw "$temporary/app-result.json")" != Accepted ]]; then
  cat "$temporary/app-result.json"
  exit 1
fi
xcrun stapler staple "$app_dir"
xcrun stapler validate "$app_dir"
spctl --assess --type execute --verbose=2 "$app_dir"

rm -rf "$dmg_root/Project Eye.app"
ditto "$app_dir" "$dmg_root/Project Eye.app"
hdiutil create -volname "Project Eye" -srcfolder "$dmg_root" -ov -format UDZO "$dmg_path"
codesign --force --timestamp --keychain "$keychain" --sign "$MACOS_SIGNING_IDENTITY" "$dmg_path"
xcrun notarytool submit "$dmg_path" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" \
  --password "$APPLE_APP_SPECIFIC_PASSWORD" --wait --output-format json > "$temporary/dmg-result.json"
if [[ "$(plutil -extract status raw "$temporary/dmg-result.json")" != Accepted ]]; then
  cat "$temporary/dmg-result.json"
  exit 1
fi
xcrun stapler staple "$dmg_path"
xcrun stapler validate "$dmg_path"
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  echo 'macOS package: **Developer ID signed and Apple notarized**, with stapled tickets for both app and DMG.' >> "$GITHUB_STEP_SUMMARY"
fi
