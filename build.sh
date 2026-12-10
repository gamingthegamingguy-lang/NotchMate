#!/bin/bash
# Build the native app and package it for installation in Applications.
set -euo pipefail
cd "$(dirname "$0")"
output="${1:-$PWD/dist}"
mkdir -p "$output"
output="$(cd "$output" && pwd)"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
app="$stage/install/NotchMate.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
arch="$(uname -m)"
swiftc -O -module-cache-path "${TMPDIR:-/tmp}/notchmate-x-module-cache" -target "$arch-apple-macos13.0" ./*.swift -o "$app/Contents/MacOS/NotchMate"
cp Info.plist "$app/Contents/"
cp NotchMate.icns "$app/Contents/Resources/"
codesign --force --sign "${SIGNING_IDENTITY:--}" --options runtime --entitlements Release.entitlements "$app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/NotchMate" --version
ditto --noextattr --norsrc -c -k --keepParent "$app" "$output/NotchMate-X.zip"
pkgbuild --component "$app" --install-location /Applications --identifier app.notchmate.personal-assistant.installer --version 10.1 "$stage/NotchMate-X.pkg"
cp "$stage/NotchMate-X.pkg" "$output/"
