#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-2-Clause-Patent
# OPD2511 PadOsk installer: idempotent, run with sudo next to PadTouchKeyboard.app / pad-osk / com.opd2511.osk.plist.
# All destination paths are hardcoded absolute paths.
set -euo pipefail

APP_DST="/Library/Input Methods/PadTouchKeyboard.app"
AGENT_DST="/usr/local/libexec/pad-osk"
PLIST_DST="/Library/LaunchAgents/com.opd2511.osk.plist"
NOTICE_DST="/usr/local/share/pad-osk/NOTICE"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_APP="$SCRIPT_DIR/PadTouchKeyboard.app"
SRC_AGENT="$SCRIPT_DIR/pad-osk"
SRC_PLIST="$SCRIPT_DIR/com.opd2511.osk.plist"

fail() { echo "error: $*" >&2; exit 1; }

[[ "$(id -u)" -eq 0 ]] || fail "run this installer with sudo"
[[ "$(uname -s)" == "Darwin" ]] || fail "this installer is for macOS only"
for tool in ditto install codesign plutil launchctl; do
    command -v "$tool" >/dev/null 2>&1 || fail "missing required tool: $tool"
done

[[ -d "$SRC_APP" ]] || fail "missing $SRC_APP (keep the script next to the unpacked PadOsk files)"
[[ -f "$SRC_AGENT" ]] || fail "missing $SRC_AGENT"
[[ -f "$SRC_PLIST" ]] || fail "missing $SRC_PLIST"

plutil -lint "$SRC_PLIST" >/dev/null || fail "invalid $SRC_PLIST"
codesign --verify --strict "$SRC_APP" || fail "PadTouchKeyboard.app signature check failed"
codesign --verify --strict "$SRC_AGENT" || fail "pad-osk signature check failed"

CONSOLE_USER="$(stat -f '%Su' /dev/console 2>/dev/null || true)"
case "$CONSOLE_USER" in
    ""|root|loginwindow|_windowserver) CONSOLE_USER="${SUDO_USER:-}" ;;
esac
CONSOLE_UID=""
if [[ -n "$CONSOLE_USER" && "$CONSOLE_USER" != "root" ]]; then
    CONSOLE_UID="$(id -u "$CONSOLE_USER" 2>/dev/null || true)"
fi

bootout_agent() {
    if [[ -n "$CONSOLE_UID" ]] && launchctl print "gui/${CONSOLE_UID}" >/dev/null 2>&1; then
        launchctl bootout "gui/${CONSOLE_UID}/com.opd2511.osk" >/dev/null 2>&1 || true
        launchctl bootout "gui/${CONSOLE_UID}" "$PLIST_DST" >/dev/null 2>&1 || true
    fi
    launchctl bootout "user/$(id -u)" "$PLIST_DST" >/dev/null 2>&1 || true
}

echo "==> Stopping any running PadOsk"
bootout_agent
killall PadTouchKeyboard >/dev/null 2>&1 || true
killall pad-osk >/dev/null 2>&1 || true
sleep 1

echo "==> Installing to fixed system paths"
mkdir -p "/Library/Input Methods" "/Library/LaunchAgents" "/usr/local/libexec" "/usr/local/share/pad-osk"

# Hardcoded, fully qualified bundle path only.
rm -rf "/Library/Input Methods/PadTouchKeyboard.app"
ditto "$SRC_APP" "$APP_DST"
install -m 0755 "$SRC_AGENT" "$AGENT_DST"
install -m 0644 "$SRC_PLIST" "$PLIST_DST"
if [[ -f "$SCRIPT_DIR/NOTICE" ]]; then
    install -m 0644 "$SCRIPT_DIR/NOTICE" "$NOTICE_DST"
fi

chown -R root:wheel "$APP_DST"
chown root:wheel "$AGENT_DST" "$PLIST_DST"
if [[ -f "$NOTICE_DST" ]]; then
    chown root:wheel "/usr/local/share/pad-osk" "$NOTICE_DST"
fi
chmod 0755 "$AGENT_DST"
chmod 0644 "$PLIST_DST"

echo "==> Loading LaunchAgent com.opd2511.osk (LoginWindow + Aqua)"
BOOTSTRAPPED=0
if [[ -n "$CONSOLE_UID" ]] && launchctl print "gui/${CONSOLE_UID}" >/dev/null 2>&1; then
    if launchctl bootstrap "gui/${CONSOLE_UID}" "$PLIST_DST" >/dev/null 2>&1; then
        BOOTSTRAPPED=1
    else
        launchctl enable "gui/${CONSOLE_UID}/com.opd2511.osk" >/dev/null 2>&1 || true
        if launchctl kickstart -k "gui/${CONSOLE_UID}/com.opd2511.osk" >/dev/null 2>&1; then
            BOOTSTRAPPED=1
        fi
    fi
    if [[ "$BOOTSTRAPPED" -eq 1 ]]; then
        launchctl enable "gui/${CONSOLE_UID}/com.opd2511.osk" >/dev/null 2>&1 || true
        launchctl kickstart -k "gui/${CONSOLE_UID}/com.opd2511.osk" >/dev/null 2>&1 || true
    fi
else
    echo "NOTE: no logged-in Aqua session for a console user; launchd loads the LaunchAgent at the next login."
fi

if [[ "$BOOTSTRAPPED" -eq 1 ]]; then
    echo "OK: com.opd2511.osk is loaded in gui/${CONSOLE_UID}"
else
    echo "WARN: could not bootstrap into an Aqua session now; log out and back in (or reboot) to load it."
fi

echo "==> Verifying with pad-osk --probe"
set +e
if [[ -n "$CONSOLE_UID" ]] && command -v sudo >/dev/null 2>&1; then
    sudo -u "$CONSOLE_USER" "$AGENT_DST" --probe
else
    "$AGENT_DST" --probe
fi
PROBE_RC=$?
set -e
if [[ "$PROBE_RC" -ne 0 ]]; then
    echo "WARN: pad-osk --probe exited ${PROBE_RC}; check the lines above (backend/osk/pogo/keyboard HID devices)."
fi

echo
echo "Installed:"
echo "  ${APP_DST}"
echo "  ${AGENT_DST}"
echo "  ${PLIST_DST}"
echo
echo "Self-check commands (10 s triage):"
echo "  ${AGENT_DST} --probe                # read-only state snapshot (run as the desktop user)"
echo "  ${AGENT_DST} --once --stderr        # one reconcile with stderr notes (run as the desktop user)"
echo "  log stream --predicate 'subsystem == \"com.opd2511.osk\"'"
if [[ -n "$CONSOLE_UID" ]]; then
    echo "  launchctl print gui/${CONSOLE_UID}/com.opd2511.osk"
fi
echo "  launchctl print system/com.opd2511.osk   # login-window instance once loaded"
echo
echo "To uninstall: sudo ${SCRIPT_DIR}/uninstall_pad_osk.sh"
