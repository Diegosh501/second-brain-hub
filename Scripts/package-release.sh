#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-}"
if [[ "$mode" != "--local-test" && "$mode" != "--notarize" ]]; then
    echo "Uso: $0 --local-test | --notarize" >&2
    exit 64
fi
if [[ "$mode" == "--notarize" ]]; then
    : "${HUB_DEVELOPER_ID:?Imposta il nome del certificato Developer ID Application}"
    : "${HUB_NOTARY_PROFILE:?Imposta il nome del profilo salvato nel Portachiavi per notarytool}"
    [[ "$HUB_DEVELOPER_ID" == "Developer ID Application: "* ]] || { echo "Serve un certificato Developer ID Application." >&2; exit 64; }
fi
./build.sh
work="$(mktemp -d)"
trap '/bin/rm -rf "$work"' EXIT
app="$work/Second Brain Hub.app"
ditto 'build/Second Brain Hub.app' "$app"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
architecture="$(uname -m)"
mkdir -p build/release
if [[ "$mode" == "--notarize" ]]; then
    /usr/bin/codesign --force --options runtime --timestamp --sign "$HUB_DEVELOPER_ID" "$app"
    /usr/bin/codesign --verify --deep --strict "$app"
    /usr/bin/ditto -c -k --norsrc --keepParent "$app" "$work/notary.zip"
    /usr/bin/xcrun notarytool submit "$work/notary.zip" --wait --keychain-profile "$HUB_NOTARY_PROFILE"
    /usr/bin/xcrun stapler staple "$app"
    /usr/bin/xcrun stapler validate "$app"
    /usr/bin/spctl --assess --type execute --verbose "$app"
    base="Second-Brain-Hub-$version-$architecture"
else
    /usr/bin/codesign --verify --deep --strict "$app"
    base="Second-Brain-Hub-$version-$architecture-SOLO-TEST-LOCALE"
fi
/usr/bin/ditto -c -k --norsrc --keepParent "$app" "$work/$base.zip"
mv "$work/$base.zip" "build/release/$base.zip"
( cd build/release; shasum -a 256 "$base.zip" > "$base.zip.sha256" )
printf 'Creati: build/release/%s.zip e relativo SHA-256\n' "$base"
