// SPDX-License-Identifier: BSD-2-Clause-Patent
// Host tests for the choice of the on-screen keyboard and HID keyboard classification.
// Ported from yzddmr6/onepluspad-2pro-macos userland/osk/tests/osk_policy.cpp (BSD-2-Clause-Patent),
// commit 4c19514fc7847b5dd0d81e6828c0347e28923fb3; adapted for OPD2511 Pad* names and Pogo/OPDPogoPower cases.
#include "../OskPolicy.h"
#include <cassert>
#include <cstdio>
#include <initializer_list>
#include <vector>

static void testDeviceClassification() {
    // Non-keyboard HID devices and boundary usages are ignored.
    assert(!pad_osk_is_external_keyboard(false, 0x046d, 0xc52b, "USB", 1u, 2u, true));
    assert(!pad_osk_is_external_keyboard(false, 0x05ac, 0x024f, "USB", 0u, 0u, true));
    assert(!pad_osk_is_external_keyboard(false, 0x05ac, 0x024f, "USB", 0u, 6u, true));
    assert(!pad_osk_is_external_keyboard(false, 0x05ac, 0x024f, "USB", 1u, 0u, true));
    assert(!pad_osk_is_external_keyboard(false, 0x05ac, 0x024f, "USB", 1u, 7u, true));   // Keypad (not Keyboard)
    assert(!pad_osk_is_external_keyboard(false, 0x05ac, 0x024f, "USB", 2u, 6u, true));   // Non-Generic-Desktop page
    assert(!pad_osk_is_external_keyboard(false, 0x05ac, 0x024f, "USB", 6u, 1u, true));   // Swapped page/usage

    // The tablet's own HID services publish Built-In.
    assert(!pad_osk_is_external_keyboard(true, 0x22d9, 0x3869, "Serial", 1u, 6u, true));
    assert(!pad_osk_is_external_keyboard(true, 0x1af4, 0x5055, "USB", 1u, 6u, true));
    assert(!pad_osk_is_external_keyboard(true, 0x1234, 0x5678, "SPI", 1u, 6u, true));
    // Built-In wins over transport and vendor.
    assert(!pad_osk_is_external_keyboard(true, 0x05ac, 0x029c, "Bluetooth", 1u, 6u, true));
    // Software/virtual keyboards never suppress OSK (PadTouchKeyboard: Built-In + Virtual).
    assert(!pad_osk_is_external_keyboard(false, 0x05ac, 0x024f, "Virtual", 1u, 6u, true));
    assert(!pad_osk_is_external_keyboard(true, 0, 0, "Virtual", 1u, 6u, true));

    // OPD2511: the combined NativeHidInput IOHIDDevice carries the touch digitizer, the SPMI power/volume button
    // Report 2 consumer bits and the Pogo keyboard's boot-keyboard reports (Report 1). Its descriptor does type
    // letters, so it is excluded only by Built-In / Transport=Virtual / non-keyboard primary usage.
    assert(!pad_osk_is_external_keyboard(true, 0, 0, "Virtual", 1u, 6u, true));           // touch-hid=1: Built-In + Virtual
    assert(!pad_osk_is_external_keyboard(false, 0, 0, "Virtual", 1u, 6u, true));          // Transport=Virtual alone
    assert(!pad_osk_is_external_keyboard(false, 0, 0, "Virtual", 0x0du, 4u, true));       // digitizerPairGuard primary 0x0d/4
    assert(!pad_osk_is_external_keyboard(true, 0, 0, "FIFO", 1u, 2u, true));              // IcelandMtpDevice (MTP trackpad, mouse)
    assert(!pad_osk_is_external_keyboard(false, 0, 0, "SPMI", 0x0cu, 1u, false));         // NativeHidInput powerKeyOnly (consumer)
    assert(!pad_osk_is_external_keyboard(false, 0, 0, "SPMI", 0x0cu, 1u, true));          // consumer control, not keyboard page

    // Non-keyboard PrimaryUsage values (e.g. BLE styluses, mice, pointers, gamepads,
    // consumer remotes, and digitizers) are rejected by the primary-usage gate.
    assert(!pad_osk_is_external_keyboard(false, 0x22d9, 0x386a, "Bluetooth Low Energy", 1u, 2u, true));  // OnePlus Pencil Pro
    assert(!pad_osk_is_external_keyboard(false, 0x046d, 0xb034, "Bluetooth Low Energy", 1u, 2u, true));  // BLE Mouse
    assert(!pad_osk_is_external_keyboard(false, 0x046d, 0xb034, "Bluetooth Low Energy", 1u, 1u, true));  // Pointer
    assert(!pad_osk_is_external_keyboard(false, 0x054c, 0x0ce6, "Bluetooth", 1u, 5u, true));             // Gamepad
    assert(!pad_osk_is_external_keyboard(false, 0x0000, 0x0000, "Bluetooth Low Energy", 12u, 1u, true)); // Consumer Control
    assert(!pad_osk_is_external_keyboard(false, 0x056a, 0x037a, "USB", 13u, 2u, true));                  // Digitizer / Pen

    // Real external USB and Bluetooth keyboards with primary usage (1, 6) count, whatever their vendor.
    assert(pad_osk_is_external_keyboard(false, 0x05ac, 0x024f, "USB", 1u, 6u, true));
    assert(pad_osk_is_external_keyboard(false, 0x3434, 0x0404, "Bluetooth Low Energy", 1u, 6u, true));   // BLE keyboard
    assert(pad_osk_is_external_keyboard(false, 0x046d, 0xb35b, "BluetoothLowEnergy", 1u, 6u, true));
    assert(pad_osk_is_external_keyboard(false, 0x1af4, 0x0001, "USB", 1u, 6u, true));
    assert(pad_osk_is_external_keyboard(false, 0x05ac, 0x029c, "Bluetooth", 1u, 6u, true));
    // The OnePlus magnetic cover keyboard, attached or over Bluetooth, is not a generic external keyboard.
    for (const char *transport : {"Serial", "Bluetooth", "Bluetooth Low Energy"})
        assert(!pad_osk_is_external_keyboard(false, 0x22d9, 0x3869, transport, 1u, 6u, true));
    // The first OnePlus Pencil calls itself a keyboard.
    assert(!pad_osk_is_external_keyboard(false, 0x330a, 0x0001, "Bluetooth Low Energy", 1u, 6u, false));
}

static void testPogoKeyboard() {
    static_assert(PAD_OSK_POGO_ONLINE_BIT == 0x1000u, "OPDPogoPower bit 12 is lampOnline");
    // No IOPMrootDomain, no property (pogo-kbd not enabled) and an idle/faulted worker all mean "no Pogo keyboard".
    assert(!pad_osk_pogo_keyboard_online(false, 0u));
    assert(!pad_osk_pogo_keyboard_online(false, PAD_OSK_POGO_ONLINE_BIT));
    assert(!pad_osk_pogo_keyboard_online(true, 0u));
    assert(!pad_osk_pogo_keyboard_online(true, 0x0fffu));          // wake-status bits only: lampOnline clear
    assert(!pad_osk_pogo_keyboard_online(true, 0xefffu));          // bits 0..11, 13..15: bit 12 clear
    assert(pad_osk_pogo_keyboard_online(true, PAD_OSK_POGO_ONLINE_BIT));
    assert(pad_osk_pogo_keyboard_online(true, 0x1000u | 0x1002u | 0x1cu));  // attached, even with wake flags set
    assert(pad_osk_pogo_keyboard_online(true, 0xffffffffu));
}

static void testLetters() {
    const auto types = [](std::initializer_list<uint8_t> d) { return pad_osk_types_letters(d.begin(), d.size()); };
    // The first OnePlus Pencil: five slots for F21 alone (#669).
    assert(!types({0x05, 1, 0x09, 6, 0xa1, 1, 0x85, 2, 0x95, 5, 0x75, 8, 0x15, 0, 0x25, 0x70, 0x05, 7, 0x19, 0x70, 0x29, 0x70, 0x81, 0, 0xc0}));
    // The boot keyboard of HID 1.11, appendix E.6: modifiers, LEDs, then six slots for the keys 0 to 101.
    assert(types({0x05, 1, 0x09, 6, 0xa1, 1, 0x05, 7, 0x19, 0xe0, 0x29, 0xe7, 0x15, 0, 0x25, 1, 0x75, 1, 0x95, 8, 0x81, 2,
                  0x95, 5, 0x05, 8, 0x19, 1, 0x29, 5, 0x91, 2, 0x95, 6, 0x75, 8, 0x25, 0x65, 0x05, 7, 0x19, 0, 0x29, 0x65, 0x81, 0, 0xc0}));
    assert(types({0x05, 7, 0x19, 4, 0x2a, 0xff, 0, 0x81, 2}));     // a bit for each key, two-byte maximum
    assert(types({0x05, 7, 0x09, 4, 0x81, 2}));
    assert(!types({0x05, 7, 0x19, 0, 0x29, 0x65, 0x91, 0}));       // an output is not a key
    assert(!types({0x05, 9, 0x19, 1, 0x29, 5, 0x81, 2}));          // mouse buttons 1 to 5
    assert(!types({0x05, 7, 0x19, 0, 0x2a, 0xff}));                // cut short
    assert(!types({}));
    // OPD2511 NativeHidInput's keyboard collection: Report 1 is a boot-keyboard style report with a usage range
    // 0..0x65, so it does declare the letter "a" despite sharing the device with consumer and digitizer reports.
    assert(types({0x05, 0x01, 0x09, 0x06, 0xa1, 0x01, 0x85, 0x01, 0x05, 0x07, 0x19, 0xe0, 0x29, 0xe7, 0x15, 0x00, 0x25, 0x01,
                  0x75, 0x01, 0x95, 0x08, 0x81, 0x02, 0x75, 0x08, 0x95, 0x01, 0x81, 0x03, 0x19, 0x00, 0x29, 0x65, 0x15, 0x00,
                  0x25, 0x65, 0x75, 0x08, 0x95, 0x06, 0x81, 0x00, 0x85, 0x02, 0x05, 0x0c, 0x09, 0x40, 0x09, 0x30, 0x09, 0xe9,
                  0x09, 0xea, 0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x04, 0x81, 0x02, 0x75, 0x04, 0x95, 0x01, 0x81, 0x03, 0xc0}));
    // Logitech's M585 mouse (#831): keys 0 to 164 and no light. With lights it is a keyboard that has a touchpad.
    std::vector<uint8_t> m585 = {
        5, 1, 9, 6, 0xa1, 1, 0x85, 1, 5, 7, 0x19, 0xe0, 0x29, 0xe7, 0x15, 0, 0x25, 1, 0x75, 1,
        0x95, 8, 0x81, 2, 0x95, 6, 0x75, 8, 0x15, 0, 0x26, 0xa4, 0, 5, 7, 0x19, 0, 0x2a, 0xa4, 0,
        0x81, 0, 0xc0, 5, 1, 9, 2, 0xa1, 1, 0x85, 2, 9, 1, 0xa1, 0, 0x95, 0x10, 0x75, 1, 0x15,
        0, 0x25, 1, 5, 9, 0x19, 1, 0x29, 0x10, 0x81, 2, 5, 1, 0x16, 1, 0xf8, 0x26, 0xff, 7, 0x75,
        0x0c, 0x95, 2, 9, 0x30, 9, 0x31, 0x81, 6, 0x15, 0x81, 0x25, 0x7f, 0x75, 8, 0x95, 1, 9, 0x38, 0x81,
        6, 0x95, 1, 5, 0x0c, 0x0a, 0x38, 2, 0x81, 6, 0xc0, 0xc0, 6, 0x43, 0xff, 0x0a, 2, 2, 0xa1, 1,
        0x85, 0x11, 0x75, 8, 0x95, 0x13, 0x15, 0, 0x26, 0xff, 0, 9, 2, 0x81, 0, 9, 2, 0x91, 0, 0xc0};
    assert(!pad_osk_types_letters(m585.data(), m585.size()));
    for (const uint8_t b : {0x05, 8, 0x19, 1, 0x29, 5, 0x91, 2}) m585.push_back(b);
    assert(pad_osk_types_letters(m585.data(), m585.size()));
}

static void testRules() {
    // Every row of the rules, with each of the facts a row does not look at both ways.
    for (unsigned bits = 0; bits < 16; ++bits) {
        for (const auto touchKeyboard : {PAD_TOUCH_ABSENT, PAD_TOUCH_STARTING, PAD_TOUCH_THERE, PAD_TOUCH_FAILED}) {
            const bool switchControl = bits & 1, keyboard = bits & 2, loginOrLocked = bits & 4, keyboardUnknown = bits & 8;
            PadOskTarget want;
            if (switchControl || (keyboardUnknown && !keyboard)) want = {PAD_OSK_LEAVE, PAD_OSK_LEAVE};
            else if (keyboard) want = {PAD_OSK_OFF, PAD_OSK_OFF};
            else if (loginOrLocked) want = {PAD_OSK_LEAVE, PAD_OSK_ON};
            else if (touchKeyboard == PAD_TOUCH_FAILED) want = {PAD_OSK_ON, PAD_OSK_ON};
            else want = {PAD_OSK_ON, PAD_OSK_OFF};
            const PadOskTarget target = pad_osk_target({switchControl, keyboard, keyboardUnknown, loginOrLocked, touchKeyboard});
            assert(target.touch == want.touch && target.system == want.system);
        }
    }
    // OPD2511 never reports an unknown keyboard source: with no Pogo property and no external HID keyboard,
    // the desktop gets PadTouchKeyboard and the system Accessibility Keyboard stays off.
    const PadOskFacts noKeyboard = {false, false, false, false, PAD_TOUCH_ABSENT};
    const PadOskTarget target = pad_osk_target(noKeyboard);
    assert(target.touch == PAD_OSK_ON && target.system == PAD_OSK_OFF);
    // Pogo keyboard attached on the desktop: both are hidden.
    const PadOskTarget pogo = pad_osk_target({false, true, false, false, PAD_TOUCH_THERE});
    assert(pogo.touch == PAD_OSK_OFF && pogo.system == PAD_OSK_OFF);
    // Lock screen / login window without a keyboard: fall back to the system Accessibility Keyboard.
    const PadOskTarget locked = pad_osk_target({false, false, false, true, PAD_TOUCH_ABSENT});
    assert(locked.touch == PAD_OSK_LEAVE && locked.system == PAD_OSK_ON);
}

// The daemon starts the touch keyboard once, and only where it is wanted: after a failure the system does.
static void testStart() {
    PadTouchKeyboard touch = PAD_TOUCH_ABSENT;
    assert(!pad_osk_starts_touch(&touch, false) && touch == PAD_TOUCH_ABSENT);
    assert(pad_osk_starts_touch(&touch, true) && touch == PAD_TOUCH_STARTING);
    for (const auto state : {PAD_TOUCH_STARTING, PAD_TOUCH_THERE, PAD_TOUCH_FAILED}) {
        touch = state;
        assert(!pad_osk_starts_touch(&touch, true) && touch == state);
    }
}

// On the desktop, the menu-bar toggle still needs PadTouchKeyboard running while a physical keyboard is present.
static void testTouchApp() {
    for (unsigned bits = 0; bits < 8; ++bits) {
        for (const auto touchKeyboard : {PAD_TOUCH_ABSENT, PAD_TOUCH_STARTING, PAD_TOUCH_THERE, PAD_TOUCH_FAILED}) {
            const bool switchControl = bits & 1, keyboard = bits & 2, loginOrLocked = bits & 4;
            const PadOskFacts now = {switchControl, keyboard, false, loginOrLocked, touchKeyboard};
            const bool wantApp = !switchControl && !loginOrLocked;
            assert(pad_osk_wants_touch_app(now) == wantApp);
            PadTouchKeyboard state = PAD_TOUCH_ABSENT;
            assert(pad_osk_starts_touch(&state, pad_osk_wants_touch_app(now)) == wantApp);
            assert(state == (wantApp ? PAD_TOUCH_STARTING : PAD_TOUCH_ABSENT));
        }
    }
    // Physical keyboard attached on the desktop: start the app for its menu-bar icon, keep auto-raise and fallback off.
    for (const auto state : {PAD_TOUCH_ABSENT, PAD_TOUCH_STARTING, PAD_TOUCH_THERE, PAD_TOUCH_FAILED}) {
        const PadOskFacts now = {false, true, false, false, state};
        const PadOskTarget target = pad_osk_target(now);
        assert(pad_osk_wants_touch_app(now));
        assert(target.touch == PAD_OSK_OFF && target.system == PAD_OSK_OFF);
    }
}

// The system's keyboard through SEQUENCE: what is wanted, whether the keyboard is on, whether it has to be switched.
struct Step {
    PadOskState wanted;
    bool enabled, switches;
};

static void testSystemKeyboard() {
    const Step sequence[] = {
        {PAD_OSK_OFF, true, true},      // at startup with a keyboard attached, still on from the last session
        {PAD_OSK_OFF, true, false},     // the user opened it
        {PAD_OSK_OFF, false, false},    // and closed it
        {PAD_OSK_ON, false, true},      // the only way to type
        {PAD_OSK_ON, true, false},
        {PAD_OSK_ON, false, true},      // the user closed it: it comes back
        {PAD_OSK_OFF, true, true},      // the touch keyboard or a real one is there
        {PAD_OSK_LEAVE, false, false},  // Switch Control is on
        {PAD_OSK_LEAVE, true, false},
        {PAD_OSK_ON, false, true},
    };
    PadOskState last = PAD_OSK_LEAVE;
    for (const Step &step : sequence) assert(pad_osk_switches(&last, step.wanted, step.enabled) == step.switches);
}

int main() {
    testDeviceClassification();
    testPogoKeyboard();
    testLetters();
    testRules();
    testStart();
    testTouchApp();
    testSystemKeyboard();
    std::puts("osk policy PASS");
    return 0;
}
