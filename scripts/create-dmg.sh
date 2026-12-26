#!/bin/bash

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${VERSION:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/OverflowBar/Resources/Info.plist")}"
DERIVED_DATA="${DERIVED_DATA:-$ROOT/.release-build}"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT/dist}"
APP="$DERIVED_DATA/Build/Products/Release/OverflowBar.app"
DMG="$OUTPUT_DIR/OverflowBar-$VERSION.dmg"
ZIP="$OUTPUT_DIR/OverflowBar-$VERSION.zip"
RW_DMG="$OUTPUT_DIR/.OverflowBar-$VERSION-rw.dmg"
STAGING="$(mktemp -d "${TMPDIR:-/tmp}/overflowbar-dmg.XXXXXX")"
MOUNT_POINT=""
PACKAGE_CACHE_ARGS=()
if [[ -n "${CLONED_SOURCE_PACKAGES_DIR:-}" ]]; then
    PACKAGE_CACHE_ARGS=(-clonedSourcePackagesDirPath "$CLONED_SOURCE_PACKAGES_DIR")
fi

cleanup() {
    if [[ -n "$MOUNT_POINT" ]]; then
        hdiutil detach "$MOUNT_POINT" -quiet >/dev/null 2>&1 || true
    fi
    rm -rf "$STAGING"
}
trap cleanup EXIT

mkdir -p "$OUTPUT_DIR"
rm -f "$DMG" "$DMG.sha256" "$ZIP" "$RW_DMG"

xcodebuild \
    -project "$ROOT/OverflowBar.xcodeproj" \
    -scheme OverflowBar \
    -configuration Release \
    -derivedDataPath "$DERIVED_DATA" \
    ${PACKAGE_CACHE_ARGS[@]+"${PACKAGE_CACHE_ARGS[@]}"} \
    ARCHS='arm64 x86_64' \
    ONLY_ACTIVE_ARCH=NO \
    build

if [[ -n "${DEVELOPER_ID_APPLICATION:-}" ]]; then
    codesign --force --deep --options runtime --timestamp \
        --sign "$DEVELOPER_ID_APPLICATION" "$APP"
else
    codesign --force --deep --sign - "$APP"
fi
codesign --verify --deep --strict --verbose=2 "$APP"

# Sparkle updates the app bundle directly, so keep a separate archive that
# contains only the signed application. zip preserves nested frameworks,
# symlinks, and executable bits without adding a __MACOSX metadata tree.
(cd "$(dirname "$APP")" && /usr/bin/zip -qry -X -y "$ZIP" "$(basename "$APP")")

ditto "$APP" "$STAGING/OverflowBar.app"
ln -s /Applications "$STAGING/Applications"

mkdir -p "$STAGING/.background"
swiftc "$ROOT/scripts/make-dmg-background.swift" -o "$STAGING/.make-dmg-background"
"$STAGING/.make-dmg-background" "$STAGING/.background/Background.png"
rm -f "$STAGING/.make-dmg-background"
printf '%s\n' \
    'Before You Install' \
    '' \
    'macOS may show a warning that OverflowBar is from an unidentified developer or cannot be verified.' \
    'This happens because this local distribution is not notarized by Apple. The warning does not mean' \
    'the app contains malware. Download OverflowBar only from the official GitHub release, then open' \
    'System Settings > Privacy & Security and choose Open Anyway if macOS blocks the first launch.' \
    '' \
    'Allow Accessibility to arrange icons and open their menus. Screen Recording is optional.' \
    'If an update interrupts access, use Repair Access in OverflowBar and approve the new copy when asked.' \
    > "$STAGING/Install Guide.txt"

hdiutil create \
    -volname "OverflowBar $VERSION" \
    -srcfolder "$STAGING" \
    -format UDRW \
    -ov \
    "$RW_DMG"

# Configure a friendly Finder presentation. This is best-effort because Finder
# is unavailable in some headless build environments; the background and guide
# remain inside the DMG even when icon placement cannot be saved.
if [[ "${SKIP_FINDER_LAYOUT:-0}" != 1 ]]; then
    ATTACH_OUTPUT="$(hdiutil attach -nobrowse "$RW_DMG")"
    MOUNT_POINT="$(printf '%s\n' "$ATTACH_OUTPUT" | sed -n 's#^.*\(/Volumes/.*\)$#\1#p' | tail -1)"
    if [[ -n "$MOUNT_POINT" ]]; then
        osascript >/dev/null <<OSA
tell application "Finder"
    tell disk "OverflowBar $VERSION"
        open
        set current view of container window to icon view
        set bounds of container window to {120, 120, 1020, 680}
        set iconOptions to icon view options of container window
        set icon size of iconOptions to 112
        set background picture of iconOptions to POSIX file "$MOUNT_POINT/.background/Background.png"
        set position of item "OverflowBar.app" to {220, 300}
        set position of item "Applications" to {680, 300}
        set position of item "Install Guide.txt" to {450, 115}
        delay 2
        close
        delay 2
        open
    end tell
end tell
OSA
        sync
    fi
    hdiutil detach "$MOUNT_POINT" -quiet >/dev/null 2>&1 || true
    MOUNT_POINT=""
fi

hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null
rm -f "$RW_DMG"

(cd "$OUTPUT_DIR" && shasum -a 256 "$(basename "$DMG")") | tee "$DMG.sha256"
echo "Created $DMG and $ZIP"
