// The key managements that a Wi-Fi network offers (IEEE 802.11, table "AKM suite selectors").
#include <CoreFoundation/CoreFoundation.h>

// Returns the numbers that iOS 6 knows, or NULL if the list can stay as it is. That is the case if
// all numbers are known, and also if none is known: a network with only WPA3 cannot work.
CFArrayRef CopyKnownKeyManagements(CFTypeRef offered);
