#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-2-Clause-Patent
# OPD2511 PadOsk uninstaller: stops the daemon/keyboard and removes only the fixed installed paths.
set -euo pipefail

APP_DST="/Library/Input Methods/PadTouchKeyboard.app"
AGENT_DST="/usr/local/libexec/pad-osk"
PLIST_DST="/Library/LaunchAgents/com.opd2511.osk.plist"
NOTICE_DST="/usr/local/share/pad-osk/NOTICE"

fail() { echo "error: $*" >&2; exit 1; }

[[ "$(id -u)" -eq 0 ]] || fail "run this uninstaller with sudo"
[[ "$(uname -s)" == "Darwin" ]] || fail "this uninstaller is for macOS only"

CONSOLE_USER="$(stat -f '%Su' /dev/console 2>/dev/null || true)"
case "$CONSOLE_USER" in
    ""|root|loginwindow|_windowserver) CONSOLE_USER="${SUDO_USER:-}" ;;
esac
CONSOLE_UID=""
if [[ -n "$CONSOLE_USER" && "$CONSOLE_USER" != "root" ]]; then
    CONSOLE_UID="$(id -u "$CONSOLE_USER" 2>/dev/null || true)"
fi

echo "==> Stopping com.opd2511.osk"
if [[ -n "$CONSOLE_UID" ]] && launchctl print "gui/${CONSOLE_UID}" >/dev/null 2>&1; then
    launchctl bootout "gui/${CONSOLE_UID}/com.opd2511.osk" >/dev/null 2>&1 || true
    launchctl bootout "gui/${CONSOLE_UID}" "$PLIST_DST" >/dev/null 2>&1 || true
fi
launchctl bootout "user/$(id -u)" "$PLIST_DST" >/dev/null 2>&1 || true
killall PadTouchKeyboard >/dev/null 2>&1 || true
killall pad-osk >/dev/null 2>&1 || true
sleep 1

echo "==> Removing installed files"
rm -f "/Library/LaunchAgents/com.opd2511.osk.plist"
rm -f "/usr/local/libexec/pad-osk"
# Hardcoded, fully qualified bundle path only.
rm -rf "/Library/Input Methods/PadTouchKeyboard.app"
rm -f "/usr/local/share/pad-osk/NOTICE"
rmdir "/usr/local/share/pad-osk" >/dev/null 2>&1 || true

echo "Uninstalled PadOsk."
echo "NOTE: if the daemon had switched the system Accessibility Keyboard on (login window / lock screen / fallback),"
echo "      it is left at its current setting; turn it off in System Settings > Accessibility > Keyboard if desired."
echo "      Log out and back in, or reboot, to also drop the LoginWindow instance of the old LaunchAgent."
