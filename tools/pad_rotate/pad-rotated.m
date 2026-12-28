// SPDX-License-Identifier: BSD-2-Clause-Patent
// Copyright (c) 2026, Leo Zhang. All rights reserved.
// OPD2511 adaptation of upstream Sm8750Rotate/daemon/sm8750-rotated.m (ported from yzddmr6/onepluspad-2pro-macos, BSD-2-Clause-Patent).
// pad-rotated: automatic display rotation and touch coordinate rotation follower for OPD2511 macOS.
//   reads    IcelandSensors properties "iceland-sensors-edge" ("top"/"left"/"bottom"/"right"/"none" or 0..3),
//            "iceland-sensors-seq" (sequence counter, moves on every published change), "sns-level" (0..4).
//   locks    auto rotation is PAUSED (held at the currently shown angle, never snapped to 0) while any of:
//              - magnetic keyboard attached: IOPMrootDomain "OPDPogoPower" bit 12 (0x1000, lampOnline) set;
//              - an external (non-builtin) display is online (CGGetOnlineDisplayList);
//              - user rotation lock preference Locked=1 (defaults write com.opd2511.rotated Locked -bool true +
//                notifyutil -p com.opd2511.rotated.prefs, or SIGHUP), or System Settings manual rotation hold.
//   rotates  MonitorPanel private framework MPDisplay -setOrientation: after checking method type encodings, then verifies by
//            reading back the public CGDisplayRotation (same mechanism as System Settings > Displays > Rotation).
//   touch    writes "touch-rotate" (0/90/180/270) ONLY from the CGDisplayRotation-read-back angle to AppleARMBacklight
//            (IcelandBacklight) with fallback to IcelandSensors; kernel TouchRotation latches it at next touch-down.
//   power    refreshes IcelandSensors "iceland-sensors-rotate-lease" = 1 every 2 s while running so the kernel's 10 Hz
//            accelerometer stream only runs with a live consumer (expires automatically within 4 s after exit; lease=0 on SIGTERM).
// Optional boot argument pad-rotate=0..3 (default 3 for this installed LaunchAgent; --level N overrides):
//   0 off (one-shot commands still work), 1 observe only, 2 rotate display, 3 rotate + touch-rotate sync.
// One-shot / bench CLI (work regardless of pad-rotate level):
//   --probe                       print all observed inputs, OPDPogoPower, MonitorPanel and read-back state (changes nothing)
//   --set DEGREES [--no-touch]    rotate once via MonitorPanel, verify by CGDisplayRotation, sync touch-rotate (unless --no-touch)
//   --sns-level N (0..4)          write sns-level to IcelandSensors (fallback AppleARMBacklight) and read back
//   --touch-rotate DEG (0/90/180/270)  write touch-rotate and read it back
//   --lease N (0 or 1)            write iceland-sensors-rotate-lease once (bench testing of accel stream)

#import <Foundation/Foundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOMessage.h>
#include <dispatch/dispatch.h>
#include <dlfcn.h>
#include <notify.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <os/log.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>
#include <time.h>
#include "AutoRotate.h"
#include "TouchRotation.h"

#define APP "com.opd2511.rotated"
#define PREFS_NOTIFICATION APP ".prefs"
#define EDGE_PROPERTY "iceland-sensors-edge"
#define SEQ_PROPERTY "iceland-sensors-seq"
#define SENSORS_LEVEL_PROPERTY "sns-level"
#define ROTATION_PROPERTY "iceland-sensors-rotation"
#define LUX_PROPERTY "iceland-sensors-lux"
#define CCT_PROPERTY "iceland-sensors-cct"
#define TOUCH_ROTATE_KEY "touch-rotate"
#define POGO_POWER_KEY "OPDPogoPower"
#define POGO_KEYBOARD_ONLINE_BIT (1u << 12)
#define ACCEL_LEASE_KEY "iceland-sensors-rotate-lease"

static os_log_t gLog;
static int gStderr, gLevel, gTestEdges, gRunning;   // gRunning: the agent's loop (not --probe / --set)
static ParAgent gAgent;

static void note(const char *fmt, ...) __attribute__((format(printf, 1, 2)));
static void note(const char *fmt, ...)
{
    char line[600];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(line, sizeof line, fmt, ap);
    va_end(ap);
    os_log(gLog, "%{public}s", line);
    if (gStderr) fprintf(stderr, "pad-rotated: %s\n", line);
}

static uint64_t nowMs(void)
{
    return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1000000;
}

// ------------------------------------------------------------------------------------------------------------- boot arguments
static char gBootArgs[2048];

static void readBootArgs(void)
{
    size_t n = sizeof gBootArgs - 1;
    if (sysctlbyname("kern.bootargs", gBootArgs, &n, NULL, 0) != 0) n = 0;
    gBootArgs[n < sizeof gBootArgs ? n : sizeof gBootArgs - 1] = 0;
}

// NAME=VALUE (or a bare NAME, "1") from the boot arguments, or NULL.
static const char *bootArg(const char *name, char *out, size_t cap)
{
    const size_t len = strlen(name);
    for (const char *p = gBootArgs; *p;) {
        while (*p == ' ') ++p;
        const char *word = p;
        while (*p && *p != ' ') ++p;
        const size_t n = (size_t)(p - word);
        if (n == len && !strncmp(word, name, len)) {
            snprintf(out, cap, "1");
            return out;
        }
        if (n > len && !strncmp(word, name, len) && word[len] == '=') {
            size_t v = n - len - 1;
            if (v >= cap) v = cap - 1;
            memcpy(out, word + len + 1, v);
            out[v] = 0;
            return out;
        }
    }
    return NULL;
}

static long bootNumber(const char *name, long fallback, long lo, long hi)
{
    char value[64];
    if (!bootArg(name, value, sizeof value)) return fallback;
    char *end = NULL;
    const long n = strtol(value, &end, 0);
    if (end == value) return fallback;
    return n < lo ? lo : n > hi ? hi : n;
}

static void configure(ParConfig *c)
{
    par_defaults(c);
    char map[64];
    if (bootArg("pad-rotate-map", map, sizeof map)) {
        int d[4], k = 0;
        for (char *p = map, *end; k < 4; ++k, p = end + 1) {
            d[k] = (int)strtol(p, &end, 10);
            if (end == p || !par_valid_degrees(d[k]) || (k < 3 && *end != ',')) break;
        }
        if (k == 4)
            for (int e = 0; e < 4; ++e) c->rot.degrees[e] = (uint16_t)d[e];
        else
            note("pad-rotate-map=%s is not four of 0/90/180/270: the default map", map);
    }
    c->rot.settle_ms = (uint32_t)bootNumber("pad-rotate-settle", c->rot.settle_ms, 0, 10000);
    c->rot.min_interval_ms = (uint32_t)bootNumber("pad-rotate-interval", c->rot.min_interval_ms, 0, 60000);
    c->detach_hold_ms = (uint32_t)bootNumber("pad-rotate-detach", c->detach_hold_ms, 0, 60000);
    // OPD2511: magnetic keyboard pauses auto rotation through par_lock (hold current angle), never forces 0 via cover.
    c->cover_lock = PAR_LOCK_IGNORE;
    gTestEdges = gTestEdges || bootNumber("pad-rotate-test", 0, 0, 1);
}

// ------------------------------------------------------------------------------------------------------------- the display
static CGDirectDisplayID gDisplayOverride;

static CGDirectDisplayID panelDisplay(void)
{
    if (gDisplayOverride) return gDisplayOverride;
    CGDirectDisplayID ids[8];
    uint32_t n = 0;
    if (CGGetOnlineDisplayList(8, ids, &n) != kCGErrorSuccess) n = 0;
    for (uint32_t i = 0; i < n; ++i)
        if (CGDisplayIsBuiltin(ids[i])) return ids[i];
    static int told;
    if (!told++) note("no built-in display among %u online displays: nothing is rotated", n);
    return kCGNullDirectDisplay;
}

static int degreesShown(CGDirectDisplayID d)
{
    if (!d) return -1;
    const int deg = ((int)(CGDisplayRotation(d) + 0.5) % 360 + 360) % 360;
    return par_valid_degrees(deg) ? deg : -1;
}

static int onConsole(void)
{
    CFDictionaryRef s = CGSessionCopyCurrentDictionary();
    static int told;
    if (!s) {
        if (!told++) note("no session dictionary (the login window?): acting as the console's session");
        return 1;
    }
    CFBooleanRef b = (CFBooleanRef)CFDictionaryGetValue(s, kCGSessionOnConsoleKey);
    const int on = b && CFGetTypeID(b) == CFBooleanGetTypeID() && CFBooleanGetValue(b);
    CFRelease(s);
    return on;
}

// ------------------------------------------------------------------------------------------------------------- WindowServer's rotation
// MonitorPanel (System Settings' display code), by its runtime names; the type encodings are compared without their offsets.
static struct {
    int ready;
    char why[200];
    Class mgr, display;
    SEL shared, withID, can, get, set, sensor;
} gMp;

static int typesAre(Method m, const char *want)
{
    if (!m) return 0;
    const char *t = method_getTypeEncoding(m);
    char s[64];
    size_t k = 0;
    for (; t && *t && k + 1 < sizeof s; ++t)
        if (*t < '0' || *t > '9') s[k++] = *t;
    s[k] = 0;
    return !strcmp(s, want);
}

static void backendInit(void)
{
    if (!dlopen("/System/Library/PrivateFrameworks/MonitorPanel.framework/MonitorPanel", RTLD_LAZY)) {
        snprintf(gMp.why, sizeof gMp.why, "MonitorPanel does not load (%s)", dlerror());
        return;
    }
    gMp.mgr = objc_getClass("MPDisplayMgr");
    gMp.display = objc_getClass("MPDisplay");
    gMp.shared = sel_registerName("sharedMgr");
    gMp.withID = sel_registerName("displayWithID:");
    gMp.can = sel_registerName("canChangeOrientation");
    gMp.get = sel_registerName("orientation");
    gMp.set = sel_registerName("setOrientation:");
    gMp.sensor = sel_registerName("hasRotationSensor");
    const char *missing = !gMp.mgr ? "class MPDisplayMgr" : !gMp.display ? "class MPDisplay"
                        : !typesAre(class_getClassMethod(gMp.mgr, gMp.shared), "@@:") ? "+[MPDisplayMgr sharedMgr] as @@:"
                        : !typesAre(class_getInstanceMethod(gMp.mgr, gMp.withID), "@@:i") ? "-[MPDisplayMgr displayWithID:] as @@:i"
                        : !typesAre(class_getInstanceMethod(gMp.display, gMp.can), "B@:") ? "-[MPDisplay canChangeOrientation] as B@:"
                        : !typesAre(class_getInstanceMethod(gMp.display, gMp.get), "i@:") ? "-[MPDisplay orientation] as i@:"
                        : !typesAre(class_getInstanceMethod(gMp.display, gMp.set), "v@:i") ? "-[MPDisplay setOrientation:] as v@:i"
                        : NULL;
    if (missing) {
        snprintf(gMp.why, sizeof gMp.why, "MonitorPanel has no %s (another macOS build?): no rotation", missing);
        return;
    }
    gMp.ready = 1;
    snprintf(gMp.why, sizeof gMp.why, "MonitorPanel MPDisplay -setOrientation:");
}

static id mpDisplay(CGDirectDisplayID d)
{
    if (!gMp.ready) return nil;
    id mgr = ((id (*)(Class, SEL))objc_msgSend)(gMp.mgr, gMp.shared);
    return mgr ? ((id (*)(id, SEL, int))objc_msgSend)(mgr, gMp.withID, (int)d) : nil;
}

static int mpBool(id display, SEL sel, int fallback)
{
    if (!display || !class_getInstanceMethod(object_getClass(display), sel) ||
        !typesAre(class_getInstanceMethod(object_getClass(display), sel), "B@:"))
        return fallback;
    return ((BOOL (*)(id, SEL))objc_msgSend)(display, sel) ? 1 : 0;
}

static int applyRotation(CGDirectDisplayID d, int degrees, char *why, size_t cap)
{
    if (!gMp.ready) {
        snprintf(why, cap, "%s", gMp.why);
        return 0;
    }
    id display = mpDisplay(d);
    if (!display) {
        snprintf(why, cap, "MonitorPanel has no display %#x", d);
        return 0;
    }
    if (!mpBool(display, gMp.can, 0)) {
        snprintf(why, cap, "WindowServer offers no rotation for display %#x (canChangeOrientation NO)", d);
        return 0;
    }
    ((void (*)(id, SEL, int))objc_msgSend)(display, gMp.set, degrees);
    snprintf(why, cap, "asked");
    return 1;
}

// ------------------------------------------------------------------------------------------------------------- the drivers
typedef struct {
    const char *service_name;
    bool named;   // a service name of the board (Sm8750BoardServices.h), else a driver class
    io_service_t service;
    io_object_t interest;
    io_iterator_t matching;
} Watched;
static Watched gSensors = {.service_name = "IcelandSensors"},
               gRoot = {.service_name = "IOPMrootDomain"},
               gTouch = {.service_name = "AppleARMBacklight"};
static int gUserLock, gLastEffLock = -1;
static IONotificationPortRef gPort;

static int readNumber(io_service_t s, const char *key, long *out)
{
    if (!s) return 0;
    CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
    CFTypeRef v = k ? IORegistryEntryCreateCFProperty(s, k, kCFAllocatorDefault, 0) : NULL;
    int ok = 0;
    if (v && CFGetTypeID(v) == CFNumberGetTypeID()) ok = CFNumberGetValue((CFNumberRef)v, kCFNumberLongType, out);
    else if (v && CFGetTypeID(v) == CFBooleanGetTypeID()) *out = CFBooleanGetValue((CFBooleanRef)v), ok = 1;
    if (v) CFRelease(v);
    if (k) CFRelease(k);
    return ok;
}

// ErhaiTouch told the rotation shown. Three failures in a row (no ErhaiTouch, or one without the property: kIOReturnUnsupported) end
// the retries until the rotation changes again, so a missing driver costs no wake-ups.
// Sm8750Sensors' edge: its name (ps_edge_name) or, from an earlier draft, the number; anything else is none.
static int readEdge(io_service_t s)
{
    if (!s) return PS_EDGE_NONE;
    CFTypeRef v = IORegistryEntryCreateCFProperty(s, CFSTR(EDGE_PROPERTY), kCFAllocatorDefault, 0);
    int edge = PS_EDGE_NONE;
    if (v && CFGetTypeID(v) == CFStringGetTypeID()) {
        char name[16];
        if (CFStringGetCString((CFStringRef)v, name, sizeof name, kCFStringEncodingUTF8))
            for (int e = PS_EDGE_TOP; e <= PS_EDGE_RIGHT; ++e)
                if (!strcmp(name, ps_edge_name(e))) edge = e;
    } else if (v && CFGetTypeID(v) == CFNumberGetTypeID()) {
        long n = -1;
        if (CFNumberGetValue((CFNumberRef)v, kCFNumberLongType, &n) && n >= PS_EDGE_TOP && n <= PS_EDGE_RIGHT) edge = (int)n;
    }
    if (v) CFRelease(v);
    return edge;
}

static int readStringProp(io_service_t s, const char *key, char *out, size_t cap)
{
    if (!s || !cap) return 0;
    CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
    CFTypeRef v = k ? IORegistryEntryCreateCFProperty(s, k, kCFAllocatorDefault, 0) : NULL;
    int ok = 0;
    if (v && CFGetTypeID(v) == CFStringGetTypeID()) ok = CFStringGetCString((CFStringRef)v, out, cap, kCFStringEncodingUTF8) ? 1 : 0;
    if (v) CFRelease(v);
    if (k) CFRelease(k);
    return ok;
}

static int pogoKeyboardOnline(void)
{
    long v = 0;
    if (!gRoot.service || !readNumber(gRoot.service, POGO_POWER_KEY, &v)) return 0;
    return (v & POGO_KEYBOARD_ONLINE_BIT) ? 1 : 0;
}

static int externalDisplayOnline(void)
{
    CGDirectDisplayID ids[16];
    uint32_t n = 0;
    if (CGGetOnlineDisplayList(16, ids, &n) != kCGErrorSuccess) return 0;
    int ext = 0;
    for (uint32_t i = 0; i < n; ++i) if (!CGDisplayIsBuiltin(ids[i])) ext++;
    return ext;
}

static kern_return_t writeIntProp(io_service_t target, const char *key, int value)
{
    if (!target || !key) return kIOReturnNoDevice;
    CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
    CFNumberRef n = CFNumberCreate(NULL, kCFNumberIntType, &value);
    const kern_return_t kr = (k && n) ? IORegistryEntrySetCFProperty(target, k, n) : kIOReturnNoMemory;
    if (n) CFRelease(n);
    if (k) CFRelease(k);
    return kr;
}

static kern_return_t writeU32Prop(io_service_t target, const char *key, uint32_t value)
{
    if (!target || !key) return kIOReturnNoDevice;
    CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
    CFNumberRef n = CFNumberCreate(NULL, kCFNumberIntType, &value);
    const kern_return_t kr = (k && n) ? IORegistryEntrySetCFProperty(target, k, n) : kIOReturnNoMemory;
    if (n) CFRelease(n);
    if (k) CFRelease(k);
    return kr;
}

static void writeLease(uint32_t value)
{
    if (gSensors.service) (void)writeU32Prop(gSensors.service, ACCEL_LEASE_KEY, value);
}

// Writes touch-rotate (0/90/180/270) to AppleARMBacklight (IcelandBacklight) or IcelandSensors (both accept "touch-rotate").
static int pushTouch(int degrees)
{
    static int failures, failedDegrees = -1;
    if (!pat_valid((uint32_t)degrees)) return 0;
    if (degrees != failedDegrees) failures = 0;
    kern_return_t kr = KERN_FAILURE;
    if (gTouch.service) kr = writeIntProp(gTouch.service, TOUCH_ROTATE_KEY, degrees);
    if (kr != KERN_SUCCESS && gSensors.service) kr = writeIntProp(gSensors.service, TOUCH_ROTATE_KEY, degrees);
    if (kr == KERN_SUCCESS) {
        note("touch told %d degrees (touch-rotate): taken", degrees);
        failures = 0;
        return 1;
    }
    failedDegrees = degrees;
    if (++failures < 3) {
        note("touch-rotate %d refused (%#x): %s", degrees, kr, gTouch.service || gSensors.service ? "driver refused" : "no target service found yet");
        return 0;
    }
    if (failures == 3) note("touch-rotate %d refused three times: not written again until the shown rotation changes", degrees);
    return 1;
}

// ------------------------------------------------------------------------------------------------------------- the policy
static CFRunLoopTimerRef gTimer, gSensorsTimer;
static long gSensorsSeq = -1;
static int gInPolicy, gAgain, gLastShown = -2, gLastWant = -2, gLastEdge = -2, gLastPogo = -2, gLastExt = -2;
static const char *gLastWhy;

static void schedule(uint64_t deadline)
{
    if (!gTimer) return;
    const uint64_t now = nowMs();
    const double in = !deadline ? 1e9 : deadline <= now ? 0.001 : (double)(deadline - now) / 1000.0;
    CFRunLoopTimerSetNextFireDate(gTimer, CFAbsoluteTimeGetCurrent() + in);
}

static void runPolicy(void)
{
    if (gInPolicy) {
        gAgain = 1;
        return;
    }
    gInPolicy = 1;
    for (int pass = 0; pass < 6; ++pass) {
        gAgain = 0;
        const CGDirectDisplayID display = panelDisplay();
        const int shown = degreesShown(display);
        uint64_t now = nowMs();
        if (shown != gLastShown) {
            note("display %#x shows %d degrees", display, shown);
            gLastShown = shown;
        }
        if (shown >= 0) par_observed(&gAgent, shown, now);
        const int can = gLevel >= 2 && gMp.ready && display && !CGDisplayIsAsleep(display) && onConsole() && externalDisplayOnline() == 0;
        const ParDecision d = par_step(&gAgent, now, can);
        if (d.want != gLastWant || d.why != gLastWhy) {
            if (d.want >= 0) note("wants %d degrees: %s%s", d.want, d.why, d.apply < 0 && gLevel < 2 ? " (observing only)" : "");
            else note("%s", d.why);
            gLastWant = d.want;
            gLastWhy = d.why;
        }
        if (d.apply >= 0) {
            char why[240];
            const int ok = applyRotation(display, d.apply, why, sizeof why);
            note("rotate %d -> %d degrees: %s", shown, d.apply, why);
            par_applied(&gAgent, d.apply, ok, nowMs());
            continue;
        }
        if (d.touch >= 0) {
            par_touch_done(&gAgent, d.touch, gLevel >= 3 ? pushTouch(d.touch) : 1, nowMs());
            continue;
        }
        if (!gAgain) break;
    }
    gInPolicy = 0;
    schedule(par_deadline(&gAgent, nowMs()));
}

static void updateLock(void)
{
    const int pogo = pogoKeyboardOnline(), ext = externalDisplayOnline();
    const int eff = gUserLock || pogo || ext > 0;
    if (eff != gLastEffLock) {
        note("effective rotation pause %s (manual pref %d, pogo keyboard %d, external displays %d)",
             eff ? "ON (auto rotation paused)" : "OFF", gUserLock, pogo, ext);
        gLastEffLock = eff;
    }
    par_lock(&gAgent, eff);
}

static void readInputs(void)
{
    const uint64_t now = nowMs();
    long v = -1;
    int edge = PS_EDGE_NONE;
    if (gTestEdges) {
        CFPreferencesAppSynchronize(CFSTR(APP));
        Boolean valid = false;
        const CFIndex e = CFPreferencesGetAppIntegerValue(CFSTR("TestEdge"), CFSTR(APP), &valid);
        edge = valid && e >= PS_EDGE_TOP && e <= PS_EDGE_RIGHT ? (int)e : PS_EDGE_NONE;
    } else if (gSensors.service && readNumber(gSensors.service, SENSORS_LEVEL_PROPERTY, &v) && v >= 4) {
        edge = readEdge(gSensors.service);
    }
    const int pogo = pogoKeyboardOnline(), ext = externalDisplayOnline();
    if (edge != gLastEdge) {
        note("edge up: %s%s", ps_edge_name(edge), gTestEdges ? " (test preference)" : gSensors.service ? "" : " (no IcelandSensors)");
        gLastEdge = edge;
    }
    if (pogo != gLastPogo || ext != gLastExt) {
        note("locks input changed: pogo keyboard online %d (was %d), external displays %d (was %d)", pogo, gLastPogo, ext, gLastExt);
        gLastPogo = pogo;
        gLastExt = ext;
    }
    updateLock();
    par_cover(&gAgent, PAR_COVER_DETACHED, now);   /* cover_lock is PAR_LOCK_IGNORE: cover never forces 0 */
    par_edge(&gAgent, edge, now);
}

// IcelandSensors publishes properties without notifications; poll seq/OPDPogoPower while inputs can matter, and refresh lease.
static uint64_t gLastLeaseMs;
static void sensorsTick(void)
{
    double next = 1.0;
    long seq = -1;
    const int active = gRunning && !gTestEdges && gSensors.service;
    const CGDirectDisplayID d = panelDisplay();
    if (active) {
        next = (d && CGDisplayIsAsleep(d)) ? 2.0 : (gLastEffLock ? 0.5 : 0.25);
        if (readNumber(gSensors.service, SEQ_PROPERTY, &seq) && seq != gSensorsSeq) {
            gSensorsSeq = seq;
            readInputs();
            runPolicy();
        } else {
            updateLock();   /* OPDPogoPower writer does not send property-change messages: catch keyboard lock changes */
            runPolicy();
        }
    } else if (gRunning) {
        updateLock();
    }
    if (gRunning && nowMs() - gLastLeaseMs >= 2000) {
        writeLease(1);
        gLastLeaseMs = nowMs();
    }
    if (gSensorsTimer) CFRunLoopTimerSetNextFireDate(gSensorsTimer, CFAbsoluteTimeGetCurrent() + next);
}

static void reloadPrefs(void)
{
    CFPreferencesAppSynchronize(CFSTR(APP));
    Boolean valid = false;
    const int locked = CFPreferencesGetAppBooleanValue(CFSTR("Locked"), CFSTR(APP), &valid) && valid;
    if (locked != gUserLock) note("manual rotation lock preference %s", locked ? "on" : "off");
    gUserLock = locked;
    updateLock();
}

static void interest(void *ctx, io_service_t service, natural_t type, void *argument)
{
    (void)service;
    (void)argument;
    Watched *w = ctx;
    if (type == kIOMessageServiceIsTerminated) {
        note("%s went away", w->service_name);
        if (w->interest) IOObjectRelease(w->interest);
        if (w->service) IOObjectRelease(w->service);
        w->interest = w->service = 0;
    }
    if (gRunning && (type == kIOMessageServicePropertyChange || type == kIOMessageServiceIsTerminated)) {
        readInputs();
        runPolicy();
        if (w == &gSensors && type == kIOMessageServiceIsTerminated) sensorsTick();
    }
}

static void matched(void *ctx, io_iterator_t iterator)
{
    Watched *w = ctx;
    for (io_service_t s; (s = IOIteratorNext(iterator));) {
        if (w->service) {
            IOObjectRelease(s);
            continue;
        }
        w->service = s;
        if (w != &gTouch) IOServiceAddInterestNotification(gPort, s, kIOGeneralInterest, interest, w, &w->interest);
        note("found %s", w->service_name);
    }
    if (gRunning) {
        readInputs();
        runPolicy();
        if (w == &gSensors) sensorsTick();
    }
}

static void watch(Watched *w)
{
    CFMutableDictionaryRef match = w->named ? IOServiceNameMatching(w->service_name) : IOServiceMatching(w->service_name);
    if (IOServiceAddMatchingNotification(gPort, kIOFirstMatchNotification, match, matched, w, &w->matching) == KERN_SUCCESS) {
        for (io_service_t s; (s = IOIteratorNext(w->matching));) {   // arms the notification and takes what is there now
            if (w->service) {
                IOObjectRelease(s);
                continue;
            }
            w->service = s;
            if (w != &gTouch) IOServiceAddInterestNotification(gPort, s, kIOGeneralInterest, interest, w, &w->interest);
            note("found %s", w->service_name);
        }
    }
}

static void reconfigured(CGDirectDisplayID display, CGDisplayChangeSummaryFlags flags, void *ctx)
{
    (void)display;
    (void)ctx;
    if (!(flags & kCGDisplayBeginConfigurationFlag)) runPolicy();
}

// ------------------------------------------------------------------------------------------------------------- one-shot modes
static int readRotationProp(io_service_t target)
{
    long v = -1;
    return target && readNumber(target, TOUCH_ROTATE_KEY, &v) ? (int)v : -1;
}

static void probe(void)
{
    CGDirectDisplayID ids[16];
    uint32_t n = 0;
    if (CGGetOnlineDisplayList(16, ids, &n) != kCGErrorSuccess) n = 0;
    printf("pad-rotated --probe: level %d (pad-rotate boot arg: %ld), test edges %d, pogo online %d, external displays %d\n",
           gLevel, bootNumber("pad-rotate", 3, 0, 3), gTestEdges, pogoKeyboardOnline(), externalDisplayOnline());
    for (uint32_t i = 0; i < n; ++i) {
        const CGRect b = CGDisplayBounds(ids[i]);
        printf("  display %#x: vendor %#x model %#x%s, %.0fx%.0f points, rotation %.0f degrees, %s%s\n", ids[i], CGDisplayVendorNumber(ids[i]),
               CGDisplayModelNumber(ids[i]), CGDisplayIsBuiltin(ids[i]) ? " (built in)" : "",
               b.size.width, b.size.height, CGDisplayRotation(ids[i]), CGDisplayIsAsleep(ids[i]) ? "asleep" : "awake",
               ids[i] == CGMainDisplayID() ? ", main" : "");
    }
    const CGDirectDisplayID d = panelDisplay();
    printf("  panel display: %#x\n  backend: %s\n", d, gMp.why);
    if (gMp.ready) {
        id display = mpDisplay(d);
        printf("  MPDisplay for %#x: %s; canChangeOrientation %d, orientation %d, hasRotationSensor %d\n", d, display ? "found" : "NONE",
               mpBool(display, gMp.can, -1),
               display ? ((int (*)(id, SEL))objc_msgSend)(display, gMp.get) : -1, mpBool(display, gMp.sensor, -1));
    }
    long level = 0, seq = -1, rot = -1, lux = -1, cct = -1;
    char sbuf[256];
    printf("  IcelandSensors: %s, sns-level %ld, edge %s, seq %ld, rotation %ld, lux %ld, cct %ld K\n",
           gSensors.service ? "found" : "not found",
           readNumber(gSensors.service, SENSORS_LEVEL_PROPERTY, &level) ? level : -1L,
           ps_edge_name(readEdge(gSensors.service)),
           readNumber(gSensors.service, SEQ_PROPERTY, &seq) ? seq : -1L,
           readNumber(gSensors.service, ROTATION_PROPERTY, &rot) ? rot : -1L,
           readNumber(gSensors.service, LUX_PROPERTY, &lux) ? lux : -1L,
           readNumber(gSensors.service, CCT_PROPERTY, &cct) ? cct : -1L);
    const char *skeys[] = {"iceland-sensors-pack", "iceland-sensors-guard", "iceland-sensors-sns", "iceland-sensors-smmu", "iceland-sensors-suid-ambient-light", "iceland-sensors-suid-rgb", "iceland-sensors-suid-accel"};
    for (unsigned i = 0; i < sizeof skeys / sizeof skeys[0]; ++i)
        printf("    %s: %s\n", skeys[i], readStringProp(gSensors.service, skeys[i], sbuf, sizeof sbuf) ? sbuf : "(absent)");
    long pogoRaw = 0;
    printf("  IOPMrootDomain %s: %s (0x%lx), keyboard online bit12=%d\n", POGO_POWER_KEY,
           gRoot.service && readNumber(gRoot.service, POGO_POWER_KEY, &pogoRaw) ? "present" : "absent", pogoRaw, pogoKeyboardOnline());
    printf("  touch-rotate on AppleARMBacklight: %d, on IcelandSensors: %d (shown display rotation: %d)\n",
           readRotationProp(gTouch.service), readRotationProp(gSensors.service), degreesShown(d));
    printf("  session on the console: %d; manual lock (pref Locked): %d\n", onConsole(), gUserLock);
}

static int setOnce(int degrees, int touch)
{
    const CGDirectDisplayID d = panelDisplay();
    char why[240];
    const int before = degreesShown(d);
    if (!applyRotation(d, degrees, why, sizeof why)) {
        printf("pad-rotated --set %d: display %#x at %d degrees: NOT asked: %s\n", degrees, d, before, why);
        return 1;
    }
    int shown = degreesShown(d);
    for (int i = 0; i < 30 && shown != degrees; ++i) {
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.1, false);
        shown = degreesShown(d);
    }
    printf("pad-rotated --set %d: display %#x %d -> %d degrees: %s\n", degrees, d, before, shown, shown == degrees ? "shown" : "NOT shown in 3 s");
    if (touch && shown >= 0) {
        const int ok = pushTouch(shown);
        printf("pad-rotated --set touch-rotate readback: %d (write %s)\n", readRotationProp(gTouch.service), ok ? "accepted" : "failed");
    }
    return shown == degrees ? 0 : 1;
}

static int setSnsLevelOnce(int lvl)
{
    if (lvl < 0 || lvl > 4) { fprintf(stderr, "pad-rotated: --sns-level takes 0..4\n"); return 2; }
    io_service_t target = gSensors.service ? gSensors.service : gTouch.service;
    if (!target) { fprintf(stderr, "pad-rotated: no IcelandSensors or AppleARMBacklight service found\n"); return 1; }
    const kern_return_t kr = writeIntProp(target, SENSORS_LEVEL_PROPERTY, lvl);
    int cur = -1;
    for (int i = 0; i < 20; ++i) {
        long lv = -1;
        if (readNumber(gSensors.service ? gSensors.service : target, SENSORS_LEVEL_PROPERTY, &lv)) cur = (int)lv;
        if (kr == KERN_SUCCESS && cur == lvl) break;
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.1, false);
    }
    printf("pad-rotated --sns-level %d: write %s (%#x), read-back sns-level %d\n", lvl, kr == KERN_SUCCESS ? "OK" : "REFUSED", kr, cur);
    return kr == KERN_SUCCESS ? 0 : 1;
}

static int setTouchRotateOnce(int deg)
{
    if (!pat_valid((uint32_t)deg)) { fprintf(stderr, "pad-rotated: --touch-rotate takes 0, 90, 180 or 270\n"); return 2; }
    const int ok = pushTouch(deg);
    const int shownProp = readRotationProp(gTouch.service);
    const int shownSns = readRotationProp(gSensors.service);
    printf("pad-rotated --touch-rotate %d: write %s, property readback backlight=%d sensors=%d (latches at next touch-down)\n",
           deg, ok ? "accepted" : "refused", shownProp, shownSns);
    return ok ? 0 : 1;
}

static int setLeaseOnce(uint32_t v)
{
    if (!gSensors.service) { fprintf(stderr, "pad-rotated: IcelandSensors not found\n"); return 1; }
    const kern_return_t kr = writeU32Prop(gSensors.service, ACCEL_LEASE_KEY, v);
    long cur = -1;
    (void)readNumber(gSensors.service, ACCEL_LEASE_KEY, &cur);
    printf("pad-rotated --lease %u: %s (%#x), readback=%ld\n", v, kr == KERN_SUCCESS ? "OK" : "REFUSED", kr, cur);
    return kr == KERN_SUCCESS ? 0 : 1;
}

// ------------------------------------------------------------------------------------------------------------- main
int main(int argc, char **argv)
{
    @autoreleasepool {
        gLog = os_log_create(APP, "agent");
        int doProbe = 0, set = -1, touch = 1, level = -1, setSns = -1, setTouch = -1, leaseVal = -1;
        for (int i = 1; i < argc; ++i) {
            if (!strcmp(argv[i], "--probe")) doProbe = 1;
            else if (!strcmp(argv[i], "--set") && i + 1 < argc) set = atoi(argv[++i]);
            else if (!strcmp(argv[i], "--touch")) touch = 1;
            else if (!strcmp(argv[i], "--no-touch")) touch = 0;
            else if (!strcmp(argv[i], "--level") && i + 1 < argc) level = atoi(argv[++i]);
            else if (!strcmp(argv[i], "--display") && i + 1 < argc) gDisplayOverride = (CGDirectDisplayID)strtoul(argv[++i], NULL, 0);
            else if (!strcmp(argv[i], "--test-edges")) gTestEdges = 1;
            else if (!strcmp(argv[i], "--stderr")) gStderr = 1;
            else if (!strcmp(argv[i], "--sns-level") && i + 1 < argc) setSns = atoi(argv[++i]);
            else if (!strcmp(argv[i], "--touch-rotate") && i + 1 < argc) setTouch = atoi(argv[++i]);
            else if (!strcmp(argv[i], "--lease") && i + 1 < argc) leaseVal = atoi(argv[++i]) ? 1 : 0;
            else {
                fprintf(stderr, "usage: pad-rotated [--probe] [--set DEGREES [--no-touch]] [--sns-level N] [--touch-rotate DEG] [--lease N] [--level N] [--display ID] [--test-edges] [--stderr]\n");
                return 2;
            }
        }
        readBootArgs();
        gLevel = level >= 0 ? (level > 3 ? 3 : level < 0 ? 0 : level) : (int)bootNumber("pad-rotate", 3, 0, 3);
        ParConfig config;
        configure(&config);
        par_init(&gAgent, &config);
        backendInit();
        gPort = IONotificationPortCreate(kIOMainPortDefault);
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(gPort), kCFRunLoopDefaultMode);
        watch(&gSensors);
        watch(&gRoot);
        watch(&gTouch);
        reloadPrefs();
        if (doProbe) {
            probe();
            return 0;
        }
        if (setSns >= 0) return setSnsLevelOnce(setSns);
        if (setTouch >= 0) return setTouchRotateOnce(setTouch);
        if (leaseVal >= 0) return setLeaseOnce((uint32_t)leaseVal);
        if (set >= 0) {
            if (!par_valid_degrees(set)) {
                fprintf(stderr, "pad-rotated: --set takes 0, 90, 180 or 270\n");
                return 2;
            }
            return setOnce(set, touch);
        }
        if (!gLevel) {
            note("pad-rotate is 0: not running");
            return 0;
        }
        const CGDirectDisplayID d = panelDisplay();
        id display = mpDisplay(d);
        note("start: level %d (%s), map %u/%u/%u/%u, settle %u ms, interval %u ms; display %#x (vendor %#x model %#x) at %d degrees; "
             "backend %s (canChangeOrientation %d, hasRotationSensor %d)",
             gLevel, gLevel == 1 ? "observe" : gLevel == 2 ? "rotate" : "rotate + touch", (unsigned)config.rot.degrees[0],
             (unsigned)config.rot.degrees[1], (unsigned)config.rot.degrees[2], (unsigned)config.rot.degrees[3],
             config.rot.settle_ms, config.rot.min_interval_ms, d, CGDisplayVendorNumber(d), CGDisplayModelNumber(d), degreesShown(d),
             gMp.why, mpBool(display, gMp.can, -1), mpBool(display, gMp.sensor, -1));
        writeLease(1);
        gLastLeaseMs = nowMs();
        gTimer = CFRunLoopTimerCreateWithHandler(NULL, CFAbsoluteTimeGetCurrent() + 1e9, 1e9, 0, 0, ^(CFRunLoopTimerRef t) {
            (void)t;
            runPolicy();
        });
        CFRunLoopAddTimer(CFRunLoopGetMain(), gTimer, kCFRunLoopDefaultMode);
        gSensorsTimer = CFRunLoopTimerCreateWithHandler(NULL, CFAbsoluteTimeGetCurrent() + 0.5, 1, 0, 0, ^(CFRunLoopTimerRef t) {
            (void)t;
            sensorsTick();
        });
        CFRunLoopAddTimer(CFRunLoopGetMain(), gSensorsTimer, kCFRunLoopDefaultMode);
        CGDisplayRegisterReconfigurationCallback(reconfigured, NULL);
        signal(SIGHUP, SIG_IGN);
        signal(SIGTERM, SIG_IGN);
        dispatch_source_t hup = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGHUP, 0, dispatch_get_main_queue());
        dispatch_source_set_event_handler(hup, ^{
            reloadPrefs();
            readInputs();
            runPolicy();
        });
        dispatch_resume(hup);
        dispatch_source_t term = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGTERM, 0, dispatch_get_main_queue());
        dispatch_source_set_event_handler(term, ^{
            writeLease(0);
            exit(0);
        });
        dispatch_resume(term);
        int token = 0;
        notify_register_dispatch(PREFS_NOTIFICATION, &token, dispatch_get_main_queue(), ^(int t) {
            (void)t;
            reloadPrefs();
            readInputs();
            runPolicy();
        });
        gRunning = 1;
        readInputs();
        runPolicy();
        sensorsTick();
        CFRunLoopRun();
    }
    return 0;
}
