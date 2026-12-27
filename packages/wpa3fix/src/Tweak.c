// WPA3Fix runs in wifid, the Wi-Fi program of iOS.
//
// The problem: wifid joins a network with the highest key management number that the network
// offers. A router with "WPA2 + WPA3" offers 2 and 8. wifid takes 8, does not know it, and stops
// with the error -3900 before it sends anything.
//
// The solution: wifid reads the offer of a network and stores the numbers in a dictionary. This
// tweak removes the unknown numbers at that moment. Then WPA2 is the highest number.
#include "KeyManagement.h"
#include "Section.h"
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <string.h>
#include <syslog.h>

typedef void (*SetValueFunction)(CFMutableDictionaryRef, const void *, const void *);

static const char KeyName[] = "IE_KEY_RSN_AUTHSELS"; // for the numbers in the dictionary
static const void *key;                              // the constant string object of wifid
static SetValueFunction originalSetValue;

static void SetValue(CFMutableDictionaryRef dictionary, const void *name, const void *value) {
    // Compare only the addresses: wifid also has dictionaries with keys that are not objects.
    CFArrayRef known = name == key ? CopyKnownKeyManagements(value) : NULL;
    originalSetValue(dictionary, name, known ?: value);
    if (known) CFRelease(known);
}

// The compiler puts a constant CFString into the program in this form.
typedef struct {
    const void *class;
    unsigned long flags;
    const char *text;
    unsigned long length;
} ConstantString;

static const void *FindConstantString(const char *text) {
    Section section = FindSection(_dyld_get_image_header(0), "__DATA", "__cfstring");
    const ConstantString *strings = (const void *)section.start;
    for (size_t i = 0; i < section.size / sizeof *strings; i++)
        if (strings[i].length == strlen(text) && !strcmp(strings[i].text, text)) return &strings[i];
    return NULL;
}

__attribute__((constructor)) static void Start(void) {
    key = FindConstantString(KeyName);
    if (!key) {
        syslog(LOG_ERR, "WPA3Fix: this version of wifid is unknown, the tweak does nothing");
        return;
    }
    void *substrate =
        dlopen("/Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate", RTLD_NOW);
    void (*hook)(void *, void *, void **) = substrate ? dlsym(substrate, "MSHookFunction") : NULL;
    if (!hook) {
        syslog(LOG_ERR, "WPA3Fix: Substrate is missing");
        return;
    }
    hook(dlsym(RTLD_DEFAULT, "CFDictionarySetValue"), SetValue, (void **)&originalSetValue);
    syslog(LOG_NOTICE, "WPA3Fix: loaded");
}
