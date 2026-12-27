#include "KeyManagement.h"

// iOS 6 knows 802.1X (1) and WPA2 with a password (2), and both with fast roaming (3, 4).
// WPA3 with a password is 8.
enum { FirstKnown = 1, LastKnown = 4 };

static bool IsKnown(CFTypeRef number) {
    int value = 0;
    return number && CFGetTypeID(number) == CFNumberGetTypeID() &&
           CFNumberGetValue(number, kCFNumberIntType, &value) && value >= FirstKnown &&
           value <= LastKnown;
}

CFArrayRef CopyKnownKeyManagements(CFTypeRef offered) {
    if (!offered || CFGetTypeID(offered) != CFArrayGetTypeID()) return NULL;
    CFIndex count = CFArrayGetCount(offered);
    CFMutableArrayRef known = CFArrayCreateMutable(NULL, count, &kCFTypeArrayCallBacks);
    for (CFIndex i = 0; i < count; i++) {
        CFTypeRef number = CFArrayGetValueAtIndex(offered, i);
        if (IsKnown(number)) CFArrayAppendValue(known, number);
    }
    CFIndex knownCount = CFArrayGetCount(known);
    if (knownCount > 0 && knownCount < count) return known;
    CFRelease(known);
    return NULL;
}
