#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-2-Clause-Patent
# Build OPD2511 pad-rotated (pad-rotated arm64e Mach-O + LaunchAgent + install scripts + NOTICE) and run portable C policy tests.
# Runs on a macOS arm64 GitHub Actions runner (macos-26) with Apple clang / codesign / plutil / lipo / ditto / unzip.
#
# Usage: tools/pad_rotate/build_pad_rotate.sh [OUTPUT_DIR [ZIP_PATH]]
# Env: PAD_ROTATE_ENTITLEMENTS=/path/to/entitlements.plist (optional; empty/absent = plain ad-hoc signature, no private entitlements)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="${1:-$SCRIPT_DIR/out}"
ZIP_PATH="${2:-$SCRIPT_DIR/../OPD2511-PadRotate-arm64.zip}"
TARGET="arm64e-apple-macos14.0"
AGENT_ID="com.opd2511.rotated"

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "error: build_pad_rotate.sh must run on macOS (CI runs-on: macos-26)" >&2
    exit 1
fi
for tool in xcrun codesign plutil lipo ditto unzip; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "error: missing required tool: $tool" >&2
        exit 1
    fi
done

CC="$(xcrun --find clang)"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
if [[ -z "$CC" || -z "$SDK" ]]; then
    echo "error: xcrun could not locate clang or macOS SDK" >&2
    exit 1
fi

BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pad-rotate-build.XXXXXX")"
trap 'rm -rf "$BUILD_DIR"' EXIT

echo "==> Running portable C policy host tests (TouchRotation, AutoRotate, AutoStream, SensorsPolicy rotation)"
"$CC" -isysroot "$SDK" -std=c11 -Wall -Wextra -Werror -O2 \
    -I "$SCRIPT_DIR" -I "$SCRIPT_DIR/tests" \
    "$SCRIPT_DIR/tests/auto_host.c" "$SCRIPT_DIR/SensorsPolicy.c" "$SCRIPT_DIR/AutoRotate.c" "$SCRIPT_DIR/AutoStream.c" \
    -o "$BUILD_DIR/auto_host"
HOST_OUT="$("$BUILD_DIR/auto_host")"
printf '%s\n' "$HOST_OUT"
if [[ "$(printf '%s\n' "$HOST_OUT" | tail -n 1 | cut -c1-4)" != "PASS" ]]; then
    echo "error: host policy tests did not report PASS" >&2
    exit 1
fi

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
if [[ "$OUT_DIR" == "/" ]]; then
    echo "error: refusing to build into /" >&2
    exit 1
fi
(
    cd "$OUT_DIR"
    rm -f ./pad-rotated ./com.opd2511.rotated.plist ./install_pad_rotate.sh ./uninstall_pad_rotate.sh ./NOTICE
)

# Note: .c files use C flags ONLY (never -fobjc-arc, which clang warns as unused on C inputs under -Werror).
C_COMMON=(-target "$TARGET" -isysroot "$SDK" -Wall -Wextra -Werror -O2 -I "$SCRIPT_DIR")
M_COMMON=("${C_COMMON[@]}" -fobjc-arc -fblocks)

echo "==> Compiling pad-rotated (arm64e)"
"$CC" "${M_COMMON[@]}" -c "$SCRIPT_DIR/pad-rotated.m" -o "$BUILD_DIR/pad-rotated.o"
for csrc in SensorsPolicy AutoRotate AutoStream; do
    "$CC" "${C_COMMON[@]}" -std=c11 -c "$SCRIPT_DIR/${csrc}.c" -o "$BUILD_DIR/${csrc}.o"
done

"$CC" -target "$TARGET" -isysroot "$SDK" -o "$OUT_DIR/pad-rotated" \
    "$BUILD_DIR/pad-rotated.o" "$BUILD_DIR/SensorsPolicy.o" "$BUILD_DIR/AutoRotate.o" "$BUILD_DIR/AutoStream.o" \
    -framework CoreFoundation -framework CoreGraphics -framework Foundation -framework IOKit -lobjc -lSystem
chmod 0755 "$OUT_DIR/pad-rotated"

echo "==> Signing pad-rotated (ad-hoc)"
if [[ -n "${PAD_ROTATE_ENTITLEMENTS:-}" ]]; then
    plutil -lint "$PAD_ROTATE_ENTITLEMENTS" >/dev/null
    codesign --force --sign - --identifier "$AGENT_ID" --entitlements "$PAD_ROTATE_ENTITLEMENTS" "$OUT_DIR/pad-rotated"
else
    codesign --force --sign - --identifier "$AGENT_ID" "$OUT_DIR/pad-rotated"
fi
codesign --verify --strict "$OUT_DIR/pad-rotated"
ARCHS="$(lipo -archs "$OUT_DIR/pad-rotated")"
if [[ "$ARCHS" != "arm64e" ]]; then
    echo "error: expected arm64e binary, got lipo archs: $ARCHS" >&2
    exit 1
fi
codesign -dv --entitlements :- "$OUT_DIR/pad-rotated" 2>&1 || true

install -m 0644 "$SCRIPT_DIR/com.opd2511.rotated.plist" "$OUT_DIR/com.opd2511.rotated.plist"
install -m 0755 "$SCRIPT_DIR/install_pad_rotate.sh" "$OUT_DIR/install_pad_rotate.sh"
install -m 0755 "$SCRIPT_DIR/uninstall_pad_rotate.sh" "$OUT_DIR/uninstall_pad_rotate.sh"
if [[ -f "$SCRIPT_DIR/NOTICE" ]]; then
    install -m 0644 "$SCRIPT_DIR/NOTICE" "$OUT_DIR/NOTICE"
fi
plutil -lint "$OUT_DIR/com.opd2511.rotated.plist" >/dev/null

mkdir -p "$(dirname "$ZIP_PATH")"
ditto -c -k --sequesterRsrc "$OUT_DIR" "$ZIP_PATH"
unzip -l "$ZIP_PATH"

echo "Build OK: pad-rotated (arm64e, ad-hoc signed), com.opd2511.rotated.plist, install/uninstall scripts, NOTICE"
echo "Artifact: $ZIP_PATH"
