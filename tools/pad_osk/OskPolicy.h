// SPDX-License-Identifier: BSD-2-Clause-Patent
// Ported from yzddmr6/onepluspad-2pro-macos userland/osk/OskPolicy.h (BSD-2-Clause-Patent),
// pinned at commit 4c19514fc7847b5dd0d81e6828c0347e28923fb3 (last osk change ed177e032dbc7db232ebbd97780936dd30821233).
// OPD2511 (OnePlus Pad 3 Pro) adaptation: Pad* naming, no Sm8750BoardServices/ErhaiKeyboard dependency.
// The Pogo keyboard presence comes from IOPMrootDomain's OPDPogoPower property (see pad_osk_pogo_keyboard_online).
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#ifdef __cplusplus
extern "C" {
#endif

static inline bool pad_osk_streq(const char *a, const char *b) {
    return a && b && strcmp(a, b) == 0;
}

// USB HID Usage Tables 1.4: Generic Desktop Page (0x01), Keyboard (0x06); Keyboard Page (0x07), "a" (0x04).
#define PAD_OSK_HID_PAGE_GENERIC_DESKTOP 0x01u
#define PAD_OSK_HID_USAGE_GD_MOUSE 0x02u
#define PAD_OSK_HID_USAGE_GD_KEYBOARD 0x06u
#define PAD_OSK_HID_PAGE_KEYBOARD 0x07u
#define PAD_OSK_HID_PAGE_LED 0x08u
#define PAD_OSK_HID_USAGE_A 0x04u

// OPD2511: IcelandPogoKeyboard.cpp does not register an IOService of its own and has no "in-use" property.
// Its key reports are injected into the combined NativeHidInput IOHIDDevice (Transport=Virtual, Built-In when touch-hid=1),
// so generic HID keyboard detection cannot see a Pogo keyboard. The only OPD2511 signal is IOPMrootDomain's
// OPDPogoPower property published by package/power/IcelandLid.inc from iceland_pogo_power_status():
//   bit 12 (0x1000) = lampOnline, set while receiveKeyboard() runs in pogo-kbd=4 mode (keyboard attached and streaming).
// When pogo-kbd is not enabled or no Pogo keyboard is attached the property is absent or bit 12 is clear.
#define PAD_OSK_POGO_POWER_KEY "OPDPogoPower"
#define PAD_OSK_POGO_ONLINE_BIT (1u << 12)
static inline bool pad_osk_pogo_keyboard_online(bool propertyPresent, uint32_t pogoPower) {
    return propertyPresent && (pogoPower & PAD_OSK_POGO_ONLINE_BIT) != 0;
}

// Whether a report descriptor (HID 1.11, 6.2.2) is that of a keyboard one types on: it has an input for the letter "a". A pen's
// button is sent as a key of a keyboard that has no other. A mouse whose buttons can send any key (Logitech's M585) has a whole
// keyboard beside its pointer, but not the lock lights of a real one.
static inline bool pad_osk_types_letters(const uint8_t *d, size_t length) {
    uint32_t page = 0, first = 0, usage = 0;
    bool letter = false, letters = false, lights = false, mouse = false;
    for (size_t i = 0; i < length;) {
        const uint8_t item = d[i++];
        const size_t size = (item & 3u) == 3u ? 4u : item & 3u;
        if (size > length - i) return false;
        uint32_t value = 0;
        for (size_t k = 0; k < size; ++k) value |= (uint32_t)d[i + k] << 8 * k;
        i += size;
        switch (item & 0xfcu) {
            case 0x04: page = value; continue;
            case 0x08: usage = value; letter |= value == PAD_OSK_HID_USAGE_A; continue;
            case 0x18: first = value; continue;
            case 0x28: letter |= first <= PAD_OSK_HID_USAGE_A && value >= PAD_OSK_HID_USAGE_A; continue;
            case 0x80: letters |= letter && page == PAD_OSK_HID_PAGE_KEYBOARD; break;
            case 0x90: lights |= page == PAD_OSK_HID_PAGE_LED; break;
            case 0xa0: mouse |= page == PAD_OSK_HID_PAGE_GENERIC_DESKTOP && usage == PAD_OSK_HID_USAGE_GD_MOUSE; break;
            case 0xb0: case 0xc0: break;
            default: continue;
        }
        letter = false;   // a main item ends the local ones
        first = usage = 0;
    }
    return letters && (lights || !mouse);
}

// Classify an IOHIDDevice as an external physical keyboard. The tablet's own HID services publish Built-In (the combined
// NativeHidInput device, the MTP trackpad and the touch digitizer), software keyboards must not hide the on-screen keyboard,
// and composite non-keyboard HID devices (such as BLE styluses, mice, gamepads, or consumer remotes whose PrimaryUsage is
// not Generic Desktop / Keyboard) must not suppress OSK merely because they expose a secondary keyboard shortcut collection
// in DeviceUsagePairs. On OPD2511 the combined NativeHidInput device (which also carries Pogo key reports, the SPMI
// power/volume buttons' Report 2 consumer bits and the touch digitizer) has Transport=Virtual and Built-In, so it is
// rejected here; the Pogo keyboard itself is detected by pad_osk_pogo_keyboard_online().
static inline bool pad_osk_is_external_keyboard(bool builtIn,
                                                uint32_t vendorId,
                                                uint32_t productId,
                                                const char *transport,
                                                uint32_t primaryUsagePage,
                                                uint32_t primaryUsage,
                                                bool typesLetters) {
    if (builtIn || !typesLetters) return false;
    if (primaryUsagePage != PAD_OSK_HID_PAGE_GENERIC_DESKTOP ||
        primaryUsage != PAD_OSK_HID_USAGE_GD_KEYBOARD) {
        return false;
    }
    // OnePlus magnetic cover keyboard, attached or over Bluetooth: never count it as a generic external keyboard.
    if (vendorId == 0x22d9u && productId == 0x3869u) return false;
    return !pad_osk_streq(transport, "Virtual");
}

// PadTouchKeyboard's application, as far as it has been heard of.
enum PadTouchKeyboard {
    PAD_TOUCH_ABSENT,    // the system starts it only when a text first has the focus, so the daemon does
    PAD_TOUCH_STARTING,
    PAD_TOUCH_THERE,     // its HID device is
    PAD_TOUCH_FAILED,    // until its device is there after all
};

static inline bool pad_osk_starts_touch(enum PadTouchKeyboard *touch, bool wanted) {
    if (!wanted || *touch != PAD_TOUCH_ABSENT) return false;
    *touch = PAD_TOUCH_STARTING;
    return true;
}

typedef struct {
    bool switchControl;    // it draws a keyboard of its own
    bool keyboard;         // the Pogo cover's or an external one
    bool keyboardUnknown;  // the keyboard source has not said yet whether a keyboard is there
    bool loginOrLocked;    // no input method runs there, the system's keyboard does
    enum PadTouchKeyboard touchKeyboard;
} PadOskFacts;

// The menu bar icon still raises or hides PadTouchKeyboard while a physical keyboard is present.
static inline bool pad_osk_wants_touch_app(PadOskFacts now) {
    return !now.switchControl && !now.loginOrLocked;
}

enum PadOskState { PAD_OSK_LEAVE, PAD_OSK_ON, PAD_OSK_OFF };

typedef struct {
    enum PadOskState touch;   // PadTouchKeyboard
    enum PadOskState system;  // the Accessibility Keyboard
} PadOskTarget;

static inline PadOskTarget pad_osk_target(PadOskFacts now) {
    PadOskTarget target = {PAD_OSK_LEAVE, PAD_OSK_LEAVE};
    if (now.switchControl || (now.keyboardUnknown && !now.keyboard)) return target;
    if (now.keyboard) {
        target.touch = target.system = PAD_OSK_OFF;
    } else {
        if (!now.loginOrLocked) target.touch = PAD_OSK_ON;
        // Not while ours is starting: the system's would stand on the desktop after every login.
        target.system = now.loginOrLocked || now.touchKeyboard == PAD_TOUCH_FAILED ? PAD_OSK_ON : PAD_OSK_OFF;
    }
    return target;
}

// Whether the system's keyboard has to be switched. Where it is the only way to type it comes back whenever it is closed;
// otherwise it is closed once and is then the user's to open. LAST is what was wanted before.
static inline bool pad_osk_switches(enum PadOskState *last, enum PadOskState wanted, bool enabled) {
    const bool changed = wanted != *last;
    *last = wanted;
    return wanted == PAD_OSK_ON ? !enabled : wanted == PAD_OSK_OFF && enabled && changed;
}

#ifdef __cplusplus
}
#endif
