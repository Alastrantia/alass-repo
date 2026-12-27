// wifiscan NAME runs on the phone. It scans for Wi-Fi networks and prints what wifid, the Wi-Fi
// daemon, understands about the network NAME, with its security. It only listens.
// wifiscan NAME join: try to join the network WITHOUT a password, to see the error of wifid.
#import <Foundation/Foundation.h>
#import <dlfcn.h>

static NSString *gName; // the network to look for
static BOOL gDone, gJoin;

// Get a function of the private MobileWiFi framework, or stop the program.
static void *Symbol(const char *name) {
    void *function = dlsym(RTLD_DEFAULT, name);
    if (!function) {
        fprintf(stderr, "missing %s\n", name);
        exit(3);
    }
    return function;
}

static void Found(CFTypeRef device, CFArrayRef networks, CFErrorRef error, void *context);

static int StartScan(CFTypeRef device) {
    return ((int (*)(CFTypeRef, CFDictionaryRef, void *, void *))Symbol(
        "WiFiDeviceClientScanAsync"))(device, (__bridge CFDictionaryRef) @{}, (void *)Found, NULL);
}

// The callback of the join. On iOS 6 the result is a number, not a CFError.
static void Joined(CFTypeRef device, CFTypeRef network, CFDictionaryRef info, long result,
                   void *context) {
    printf("join: %ld\n", result);
    gDone = YES;
}

static void Join(CFTypeRef device, id network, NSDictionary *record) {
    NSString *security = [record[@"RSN_IE"][@"IE_KEY_RSN_AUTHSELS"] description];
    printf("auth %s\n", [[security stringByReplacingOccurrencesOfString:@"\n"
                                                             withString:@""] UTF8String]);
    int error =
        ((int (*)(CFTypeRef, CFTypeRef, void *, void *))Symbol("WiFiDeviceClientAssociateAsync"))(
            device, (__bridge CFTypeRef)network, (void *)Joined, NULL);
    printf("asked: %d\n", error);
    if (error) gDone = YES;
}

// The callback of the scan.
static void Found(CFTypeRef device, CFArrayRef networks, CFErrorRef error, void *context) {
    printf("%d networks%s\n", networks ? (int)CFArrayGetCount(networks) : 0,
           error ? " (error)" : "");
    for (id network in (__bridge NSArray *)networks) {
        CFTypeRef reference = (__bridge CFTypeRef)network;
        NSString *name = (__bridge NSString *)((CFStringRef (*)(CFTypeRef))Symbol(
            "WiFiNetworkGetSSID"))(reference);
        NSDictionary *record = CFBridgingRelease(
            ((CFDictionaryRef (*)(CFTypeRef))Symbol("WiFiNetworkCopyRecord"))(reference));
        BOOL wanted = [name isEqualToString:gName];
        if (wanted && !gJoin) printf("== %s\n%s\n", name.UTF8String, record.description.UTF8String);
        if (wanted && gJoin) {
            Join(device, network, record);
            return;
        }
    }
    if (networks && CFArrayGetCount(networks))
        gDone = YES;
    else if (!gDone) {
        usleep(700000); // an empty result: wait 0.7 s and scan again
        StartScan(device);
    }
}

int main(int argc, char **argv) {
    @autoreleasepool {
        setvbuf(stdout, NULL, _IONBF, 0);
        gName = argc > 1 ? @(argv[1]) : @"";
        gJoin = argc > 2;
        dlopen("/System/Library/PrivateFrameworks/MobileWiFi.framework/MobileWiFi",
               RTLD_NOW | RTLD_GLOBAL);
        CFTypeRef manager =
            ((CFTypeRef (*)(CFAllocatorRef, int))Symbol("WiFiManagerClientCreate"))(NULL, 0);
        if (!manager) {
            puts("no manager");
            return 1;
        }
        ((void (*)(CFTypeRef, CFRunLoopRef, CFStringRef))Symbol(
            "WiFiManagerClientScheduleWithRunLoop"))(manager, CFRunLoopGetCurrent(),
                                                     kCFRunLoopDefaultMode);
        NSArray *devices = CFBridgingRelease(
            ((CFArrayRef (*)(CFTypeRef))Symbol("WiFiManagerClientCopyDevices"))(manager));
        if (!devices.count) {
            puts("no device");
            return 1;
        }
        CFTypeRef device = (__bridge CFTypeRef)devices[0];
        printf("power: %d\n", ((int (*)(CFTypeRef))Symbol("WiFiDeviceClientGetPower"))(device));
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.5, false);
        int error = StartScan(device);
        if (error) printf("scan: %d\n", error);
        for (int i = 0; i < 150 && !gDone; i++) // 15 s at most
            CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.1, false);
        return !gDone;
    }
}
