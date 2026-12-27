// Lets Python call CopyKnownKeyManagements() with numbers.
#include "KeyManagement.h"

// Returns the count of the numbers in `known`, or -1 if the list stays as it is.
int KnownKeyManagements(const int *offered, int count, int *known) {
    CFMutableArrayRef list = CFArrayCreateMutable(NULL, count, &kCFTypeArrayCallBacks);
    for (int i = 0; i < count; i++) {
        CFNumberRef number = CFNumberCreate(NULL, kCFNumberIntType, &offered[i]);
        CFArrayAppendValue(list, number);
        CFRelease(number);
    }
    CFArrayRef result = CopyKnownKeyManagements(list);
    CFRelease(list);
    if (!result) return -1;
    int resultCount = (int)CFArrayGetCount(result);
    for (int i = 0; i < resultCount; i++)
        CFNumberGetValue(CFArrayGetValueAtIndex(result, i), kCFNumberIntType, &known[i]);
    CFRelease(result);
    return resultCount;
}

int AcceptsOtherObjects(void) {
    return !CopyKnownKeyManagements(NULL) && !CopyKnownKeyManagements(CFSTR("text"));
}
