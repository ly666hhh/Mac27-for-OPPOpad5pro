#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-2-Clause-Patent
# OPD2511 pad-rotated installer: idempotent, run with sudo next to pad-rotated / com.opd2511.rotated.plist.
# Fixed destination paths only; never touches kernel, bootargs, trustcache or sensor pack.
set -euo pipefail

BIN_DST="/usr/local/libexec/pad-rotated"
PLIST_DST="/Library/LaunchAgents/com.opd2511.rotated.plist"
NOTICE_DIR="/usr/local/share/pad-rotated"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_BIN="$SCRIPT_DIR/pad-rotated"
SRC_PLIST="$SCRIPT_DIR/com.opd2511.rotated.plist"

fail() { echo "error: $*" >&2; exit 1; }

[[ "$(id -u)" -eq 0 ]] || fail "run this installer with sudo"
[[ "$(uname -s)" == "Darwin" ]] || fail "this installer is for macOS only"
for tool in install plutil codesign launchctl killall stat; do
    command -v "$tool" >/dev/null 2>&1 || fail "missing required tool: $tool"
done
[[ -f "$SRC_BIN" ]] || fail "missing $SRC_BIN (run next to the unpacked pad-rotated binary)"
[[ -f "$SRC_PLIST" ]] || fail "missing $SRC_PLIST"
plutil -lint "$SRC_PLIST" >/dev/null || fail "invalid $SRC_PLIST"
codesign --verify --strict "$SRC_BIN" || fail "pad-rotated signature check failed"

CONSOLE_UID="$(stat -f '%u' /dev/console 2>/dev/null || echo 0)"
if [[ "$CONSOLE_UID" == "0" ]]; then
    echo "note: no GUI user currently on console; LaunchAgent loads at login window / next login" >&2
fi

echo "==> Stopping any running pad-rotated"
launchctl bootout "gui/${CONSOLE_UID}/com.opd2511.rotated" >/dev/null 2>&1 || true
launchctl bootout "gui/${CONSOLE_UID}" "$PLIST_DST" >/dev/null 2>&1 || true
killall pad-rotated >/dev/null 2>&1 || true
sleep 1

echo "==> Installing to fixed system paths"
mkdir -p /usr/local/libexec /Library/LaunchAgents "$NOTICE_DIR"
install -m 0755 "$SRC_BIN" "$BIN_DST"
install -m 0644 "$SRC_PLIST" "$PLIST_DST"
if [[ -f "$SCRIPT_DIR/NOTICE" ]]; then
    install -m 0644 "$SCRIPT_DIR/NOTICE" "$NOTICE_DIR/NOTICE"
fi
chown root:wheel "$BIN_DST" "$PLIST_DST" "$NOTICE_DIR"
if [[ -f "$NOTICE_DIR/NOTICE" ]]; then
    chown root:wheel "$NOTICE_DIR/NOTICE"
fi
chmod 0755 "$BIN_DST"
chmod 0644 "$PLIST_DST"

echo "==> Loading LaunchAgent com.opd2511.rotated (LoginWindow + Aqua via /Library/LaunchAgents)"
if [[ "$CONSOLE_UID" != "0" ]] && launchctl print "gui/${CONSOLE_UID}" >/dev/null 2>&1; then
    if launchctl bootstrap "gui/${CONSOLE_UID}" "$PLIST_DST" >/dev/null 2>&1; then
        :
    else
        launchctl enable "gui/${CONSOLE_UID}/com.opd2511.rotated" >/dev/null 2>&1 || true
        launchctl kickstart -k "gui/${CONSOLE_UID}/com.opd2511.rotated" >/dev/null 2>&1 || true
    fi
    launchctl enable "gui/${CONSOLE_UID}/com.opd2511.rotated" >/dev/null 2>&1 || true
    launchctl kickstart -k "gui/${CONSOLE_UID}/com.opd2511.rotated" >/dev/null 2>&1 || true
fi

echo "pad-rotated installed."
echo "Verify: sudo $BIN_DST --probe"
echo "Logs:   log show --last 5m --predicate 'subsystem == \"com.opd2511.rotated\"'"
