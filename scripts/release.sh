#!/bin/bash
# Builds a universal, signed and notarized mDiff.app, packed as a DMG and a ZIP in ./dist.
#
# usage: scripts/release.sh [tag]        e.g. scripts/release.sh v0.3.0
#
# env:
#   SIGN_IDENTITY     codesign identity, e.g. "Developer ID Application". Empty: ad-hoc signing, no notarization.
#   NOTARY_KEY_PATH   App Store Connect API key (.p8) for notarytool
#   NOTARY_KEY_ID     its key id
#   NOTARY_ISSUER_ID  its issuer id
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(sed -n 's/^ *CFBundleShortVersionString: *"\(.*\)"/\1/p' project.yml)
CLI_VERSION=$(sed -n 's/^let version = "mdiff \(.*\)"/\1/p' Sources/mdiff/main.swift)
[ "$VERSION" = "$CLI_VERSION" ] || { echo "version mismatch: project.yml $VERSION, mdiff $CLI_VERSION"; exit 1; }
if [ -n "${1:-}" ] && [ "${1#v}" != "$VERSION" ]; then
    echo "tag $1 does not match version $VERSION in project.yml"; exit 1
fi

IDENTITY=${SIGN_IDENTITY:-}
NOTARIZE=0
[ -n "$IDENTITY" ] && [ -n "${NOTARY_KEY_PATH:-}" ] && NOTARIZE=1
DIST=dist
APP=build/Build/Products/Release/mDiff.app
rm -rf "$DIST" build && mkdir -p "$DIST"

echo "==> building mdiff $VERSION (universal)"
swift build -c release --arch arm64 --arch x86_64 --product mdiff
CLI="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/mdiff"
xcodegen generate --quiet
xcodebuild -project mDiff.xcodeproj -scheme mDiff -configuration Release -derivedDataPath build \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO -quiet build
mkdir -p "$APP/Contents/Helpers"
cp "$CLI" "$APP/Contents/Helpers/mdiff"

sign() {
    if [ -n "$IDENTITY" ]; then
        codesign --force --timestamp --options runtime --sign "$IDENTITY" "$@"
    else
        codesign --force --sign - "$@"
    fi
}

echo "==> signing (${IDENTITY:-ad-hoc})"
sign "$APP/Contents/Helpers/mdiff"
sign --entitlements App/mDiff.entitlements "$APP"
codesign --verify --strict --deep --verbose=2 "$APP"

notarize() {
    echo "==> notarizing $(basename "$1")"
    local out id status
    out=$(xcrun notarytool submit "$1" --key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" \
          --issuer "$NOTARY_ISSUER_ID" --wait --output-format json)
    echo "$out"
    id=$(echo "$out" | plutil -extract id raw -)
    status=$(echo "$out" | plutil -extract status raw -)
    if [ "$status" != "Accepted" ]; then
        xcrun notarytool log "$id" --key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID" || true
        exit 1
    fi
}

if [ $NOTARIZE = 1 ]; then
    ditto -c -k --keepParent "$APP" "$DIST/notarize.zip"
    notarize "$DIST/notarize.zip"
    rm "$DIST/notarize.zip"
    xcrun stapler staple "$APP"
fi

echo "==> packing"
ZIP="$DIST/mDiff-$VERSION.zip"
DMG="$DIST/mDiff-$VERSION.dmg"
ditto -c -k --keepParent "$APP" "$ZIP"
STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "mDiff $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$DMG"
rm -rf "$STAGE"
if [ -n "$IDENTITY" ]; then codesign --force --timestamp --sign "$IDENTITY" "$DMG"; fi
if [ $NOTARIZE = 1 ]; then
    notarize "$DMG"
    xcrun stapler staple "$DMG"
    spctl --assess --type execute --verbose=2 "$APP"
    spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
fi

(cd "$DIST" && shasum -a 256 *.dmg *.zip > SHA256SUMS)

# release notes: this version's section of the changelog
awk -v v="$VERSION" '/^## /{p = index($0, "[" v "]") || index($0, " " v)} p' CHANGELOG.md | tail -n +2 > "$DIST/notes.md"
echo "==> done"
ls -l "$DIST"
