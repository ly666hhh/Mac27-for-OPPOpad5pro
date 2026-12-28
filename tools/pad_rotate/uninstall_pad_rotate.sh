#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-2-Clause-Patent
# OPD2511 pad-rotated uninstaller: run with sudo. Leaves sensors kernel driver and pack untouched.
set -euo pipefail

BIN_DST="/usr/local/libexec/pad-rotated"
PLIST_DST="/Library/LaunchAgents/com.opd2511.rotated.plist"
NOTICE_DIR="/usr/local/share/pad-rotated"

[[ "$(id -u)" -eq 0 ]] || { echo "error: run with sudo" >&2; exit 1; }
[[ "$(uname -s)" == "Darwin" ]] || { echo "error: macOS only" >&2; exit 1; }

CONSOLE_UID="$(stat -f '%u' /dev/console 2>/dev/null || echo 0)"

echo "==> Resetting touch-rotate and releasing accel lease before removing binary"
if [[ -x "$BIN_DST" ]]; then
    "$BIN_DST" --touch-rotate 0 >/dev/null 2>&1 || true
    "$BIN_DST" --lease 0 >/dev/null 2>&1 || true
fi

echo "==> Unloading LaunchAgent"
launchctl bootout "gui/${CONSOLE_UID}/com.opd2511.rotated" >/dev/null 2>&1 || true
launchctl bootout "gui/${CONSOLE_UID}" "$PLIST_DST" >/dev/null 2>&1 || true
killall pad-rotated >/dev/null 2>&1 || true

rm -f "$BIN_DST" "$PLIST_DST"
rm -rf "$NOTICE_DIR"
echo "pad-rotated uninstalled."
