#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-2-Clause-Patent
# Build, ad-hoc sign and stage OPD2511 PadOsk (PadTouchKeyboard.app + pad-osk + LaunchAgent + install scripts).
# Runs on a macOS arm64 runner (GitHub Actions macos-26) with the standard Apple clang / codesign tools.
#
# Usage: tools/pad_osk/build_pad_osk.sh [OUTPUT_DIR [ZIP_PATH]]
# Defaults: OUTPUT_DIR=tools/pad_osk/out, ZIP_PATH=<parent of OUTPUT_DIR>/OPD2511-PadOsk-arm64.zip
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="${1:-$SCRIPT_DIR/out}"
ZIP_PATH="${2:-}"

APP_ID="com.opd2511.inputmethod.touchkeyboard"
APP_NAME="PadTouchKeyboard"
APP_BUNDLE="${APP_NAME}.app"
AGENT_ID="com.opd2511.osk"
BUNDLE_VERSION="1.0.0"
TARGET="arm64e-apple-macos14.0"

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "error: build_pad_osk.sh must run on macOS" >&2
    exit 1
fi
for tool in xcrun codesign plutil ditto lipo unzip; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "error: missing required tool: $tool" >&2
        exit 1
    fi
done

CC="$(xcrun --find clang)"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
if [[ -z "$CC" || -z "$SDK" ]]; then
    echo "error: xcrun could not locate clang or the macOS SDK" >&2
    exit 1
fi

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
if [[ "$OUT_DIR" == "/" ]]; then
    echo "error: refusing to build into /" >&2
    exit 1
fi
# Clean only the fixed names this script produces.
(
    cd "$OUT_DIR"
    rm -rf "./${APP_BUNDLE}"
    rm -f ./pad-osk ./com.opd2511.osk.plist ./install_pad_osk.sh ./uninstall_pad_osk.sh ./NOTICE
)

BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pad-osk-build.XXXXXX")"
trap 'rm -rf "$BUILD_DIR"' EXIT

COMMON_FLAGS=(
    -target "$TARGET"
    -isysroot "$SDK"
    -Wall -Wextra -Werror
    -O2
    -fobjc-arc
    -fblocks
    -I "$SCRIPT_DIR"
)
DEFINES=(
    "-DTOUCH_KEYBOARD_ID=\"${APP_ID}\""
    "-DTOUCH_KEYBOARD_PRODUCT=\"${APP_NAME}\""
    "-DTOUCH_KEYBOARD_APP=\"/Library/Input Methods/${APP_BUNDLE}\""
)

compile_source() { # <source.m> <object.o>
    "$CC" "${COMMON_FLAGS[@]}" "${DEFINES[@]}" -c "$SCRIPT_DIR/$1" -o "$2"
}

link_binary() { # <object.o> <output> <framework>...
    local obj="$1" out="$2"
    shift 2
    local frameworks=()
    local f
    for f in "$@"; do
        frameworks+=(-framework "$f")
    done
    mkdir -p "$(dirname "$out")"
    "$CC" -target "$TARGET" -isysroot "$SDK" -o "$out" "$obj" "${frameworks[@]}" -lobjc -lSystem
    chmod 0755 "$out"
}

echo "==> Compiling pad-osk (daemon)"
compile_source pad-osk.m "$BUILD_DIR/pad-osk.o"
link_binary "$BUILD_DIR/pad-osk.o" "$OUT_DIR/pad-osk" \
    Carbon CoreFoundation CoreGraphics Foundation IOKit AppKit

APP_DIR="$OUT_DIR/${APP_BUNDLE}"
echo "==> Compiling PadTouchKeyboard.app (InputMethodKit palette)"
compile_source TouchKeyboard.m "$BUILD_DIR/TouchKeyboard.o"
link_binary "$BUILD_DIR/TouchKeyboard.o" "$APP_DIR/Contents/MacOS/${APP_NAME}" \
    Carbon CoreFoundation CoreGraphics Foundation IOKit AppKit InputMethodKit QuartzCore

mkdir -p "$APP_DIR/Contents/Resources/en.lproj" "$APP_DIR/Contents/Resources/zh-Hans.lproj"
cat > "$APP_DIR/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleDisplayName</key><string>On-Screen Keyboard</string>
  <key>CFBundleExecutable</key><string>PadTouchKeyboard</string>
  <key>CFBundleIdentifier</key><string>com.opd2511.inputmethod.touchkeyboard</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>On-Screen Keyboard</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.0</string>
  <key>CFBundleVersion</key><string>1.0.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>InputMethodType</key><string>palette</string>
  <key>ComponentInvisibleInSystemUI</key><true/>
  <key>InputMethodConnectionName</key><string>com.opd2511.inputmethod.touchkeyboard_Connection</string>
  <key>InputMethodServerControllerClass</key><string>TouchKeyboardController</string>
  <key>tsInputMethodCharacterRepertoireKey</key>
  <array><string>Latn</string></array>
  <key>NSHumanReadableCopyright</key><string>Portions Copyright © 2026 yzddMr6 and contributors (BSD-2-Clause-Patent); OPD2511 port.</string>
</dict>
</plist>
PLIST

cat > "$APP_DIR/Contents/Resources/en.lproj/InfoPlist.strings" <<'STRINGS'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDisplayName</key><string>On-Screen Keyboard</string>
  <key>CFBundleName</key><string>On-Screen Keyboard</string>
</dict>
</plist>
STRINGS

cat > "$APP_DIR/Contents/Resources/zh-Hans.lproj/InfoPlist.strings" <<'STRINGS'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDisplayName</key><string>屏幕键盘</string>
  <key>CFBundleName</key><string>屏幕键盘</string>
</dict>
</plist>
STRINGS

echo "==> Staging LaunchAgent, install scripts and NOTICE"
cp "$SCRIPT_DIR/com.opd2511.osk.plist" "$OUT_DIR/com.opd2511.osk.plist"
install -m 0755 "$SCRIPT_DIR/install_pad_osk.sh" "$OUT_DIR/install_pad_osk.sh"
install -m 0755 "$SCRIPT_DIR/uninstall_pad_osk.sh" "$OUT_DIR/uninstall_pad_osk.sh"
install -m 0644 "$SCRIPT_DIR/NOTICE" "$OUT_DIR/NOTICE"

if [[ "$BUNDLE_VERSION" != "$(plutil -extract CFBundleVersion raw "$APP_DIR/Contents/Info.plist")" ]]; then
    echo "error: Info.plist CFBundleVersion does not match ${BUNDLE_VERSION}" >&2
    exit 1
fi

echo "==> Validating plists"
plutil -lint "$APP_DIR/Contents/Info.plist"
plutil -lint "$OUT_DIR/com.opd2511.osk.plist"
plutil -lint "$SCRIPT_DIR/entitlements_keyboard.plist"
plutil -lint "$SCRIPT_DIR/entitlements_agent.plist"

echo "==> Ad-hoc signing pad-osk (identifier ${AGENT_ID})"
codesign --force --sign - --identifier "$AGENT_ID" \
    --entitlements "$SCRIPT_DIR/entitlements_agent.plist" "$OUT_DIR/pad-osk"

echo "==> Ad-hoc signing ${APP_BUNDLE} (identifier ${APP_ID})"
codesign --force --sign - \
    --entitlements "$SCRIPT_DIR/entitlements_keyboard.plist" "$APP_DIR"

verify_entitlement() { # <target> <literal>
    local target="$1" needle="$2" output
    output="$(codesign -dv --entitlements :- "$target" 2>&1)"
    if ! grep -qF "$needle" <<<"$output"; then
        echo "error: ${target} is missing ${needle}" >&2
        echo "$output" >&2
        exit 1
    fi
}

echo "==> Verifying signatures and entitlements"
codesign --verify --strict --verbose=2 "$OUT_DIR/pad-osk"
codesign --verify --strict --verbose=2 "$APP_DIR"
verify_entitlement "$OUT_DIR/pad-osk" "Identifier=${AGENT_ID}"
verify_entitlement "$OUT_DIR/pad-osk" "com.apple.private.accessibility.visuals"
verify_entitlement "$APP_DIR" "Identifier=${APP_ID}"
verify_entitlement "$APP_DIR" "com.apple.developer.hid.virtual.device"

for bin in "$OUT_DIR/pad-osk" "$APP_DIR/Contents/MacOS/${APP_NAME}"; do
    archs="$(lipo -archs "$bin")"
    if [[ "$archs" != "arm64e" ]]; then
        echo "error: ${bin} architecture is '${archs}', expected arm64e" >&2
        exit 1
    fi
done

echo "==> Signature details"
codesign -dv --entitlements :- "$OUT_DIR/pad-osk" 2>&1 || true
echo "---"
codesign -dv --entitlements :- "$APP_DIR" 2>&1 || true

echo "==> Staged in ${OUT_DIR}"
ls -la "$OUT_DIR"

if [[ -z "$ZIP_PATH" ]]; then
    ZIP_PATH="$(dirname "$OUT_DIR")/OPD2511-PadOsk-arm64.zip"
fi
if [[ "$(basename "$ZIP_PATH")" != "OPD2511-PadOsk-arm64.zip" ]]; then
    echo "error: ZIP_PATH must end with OPD2511-PadOsk-arm64.zip" >&2
    exit 1
fi
if [[ -e "$ZIP_PATH" ]]; then
    rm -f "$ZIP_PATH"
fi
mkdir -p "$(dirname "$ZIP_PATH")"
echo "==> Packaging $(basename "$ZIP_PATH")"
(cd "$OUT_DIR" && ditto -c -k --sequesterRsrc . "$ZIP_PATH")
unzip -l "$ZIP_PATH"

echo "Build OK: ${APP_BUNDLE}, pad-osk, com.opd2511.osk.plist, install_pad_osk.sh, uninstall_pad_osk.sh, NOTICE"
echo "Artifact: ${ZIP_PATH}"
