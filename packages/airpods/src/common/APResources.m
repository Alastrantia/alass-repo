#import "APResources.h"
#import "APModel.h"
#import "APPods.h"
#include <dlfcn.h>
#include <notify.h>

#if TARGET_OS_MACCATALYST // the screen tests: everything is in the app, or in the folder of the
                          // test
#define RESOURCES [NSBundle mainBundle].resourcePath
#define PREFERENCES [@(getenv("ALASS_HOME")) stringByAppendingPathComponent:@"preferences.plist"]
#else
#define RESOURCES @"/Library/Application Support/AirPods"
#define PREFERENCES @"/var/mobile/Library/Preferences/dev.alass.airpods.plist"
#endif

NSString *APText(NSString *key) {
    static NSBundle *bundle;
    if (!bundle) bundle = [NSBundle bundleWithPath:RESOURCES];
    return [bundle localizedStringForKey:key value:key table:nil];
}

// ---- pictures ----

// UIKit unpacks a PNG when it draws it for the first time. On an iPhone 4 this stops an animation.
// Thus draw the picture into a bitmap now, in the format that the screen uses.
static UIImage *Unpack(UIImage *image) {
    CGImageRef source = image.CGImage;
    size_t width = CGImageGetWidth(source), height = CGImageGetHeight(source);
    CGColorSpaceRef colors = CGColorSpaceCreateDeviceRGB();
    CGContextRef context =
        CGBitmapContextCreate(NULL, width, height, 8, 0, colors,
                              kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(colors);
    if (!context) return image;
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), source);
    CGImageRef bitmap = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    UIImage *result = [UIImage imageWithCGImage:bitmap scale:2 orientation:UIImageOrientationUp];
    CGImageRelease(bitmap);
    return result;
}

UIImage *APImage(NSString *name) {
    static NSCache *cache; // NSCache is safe on all threads
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    UIImage *image = [cache objectForKey:name];
    if (image) return image;
    image = [UIImage
        imageWithContentsOfFile:[NSString stringWithFormat:@"%@/%@@2x.png", RESOURCES, name]];
    if (!image) return nil;
    image = Unpack(image);
    [cache setObject:image forKey:name];
    return image;
}

void APPreloadImages(int product) {
    APModel *model = [APModel modelWithProduct:product];
    if (!model) return;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        NSMutableArray *names =
            [@[ @"slab", @"slab-green", @"slab-green-cap", @"slab-red", @"slab-red-cap", @"bolt" ]
                mutableCopy];
        if (model.isHeadphones) {
            [names addObject:model.pictures];
        } else {
            for (NSString *part in @[ @"l", @"r", @"c" ])
                [names addObject:[NSString stringWithFormat:@"%@-%@", model.pictures, part]];
        }
        for (int mode = APModeOff; mode <= APModeAdaptive; mode++) {
            NSString *name = [@"seg-" stringByAppendingString:APModeKey(mode)];
            [names addObject:name];
            [names addObject:[name stringByAppendingString:@"-on"]];
        }
        for (NSString *name in names)
            APImage(name);
    });
}

// ---- preferences ----

const char *const APPreferencesChanged = "dev.alass.airpods.prefs";
const char *const APConnect = "dev.alass.airpods.connect";
const char *const APDisconnect = "dev.alass.airpods.disconnect";
static NSDictionary *preferences;

BOOL APPreference(NSString *key, BOOL standard) {
    static int token;
    if (!token) {
        // Settings changes the file, SpringBoard reads it. Read it again only after a change.
        notify_register_dispatch(APPreferencesChanged, &token, dispatch_get_main_queue(),
                                 ^(int t) { preferences = nil; });
    }
    if (!preferences) preferences = [NSDictionary dictionaryWithContentsOfFile:PREFERENCES] ?: @{};
    id value = preferences[key];
    return value ? [value boolValue] : standard;
}

void APSetPreference(NSString *key, id value) {
    NSMutableDictionary *changed = [NSMutableDictionary dictionaryWithContentsOfFile:PREFERENCES]
                                       ?: [NSMutableDictionary dictionary];
    changed[key] = value;
    [changed writeToFile:PREFERENCES atomically:YES];
    preferences = nil;
    notify_post(APPreferencesChanged);
}

// ---- the phone ----

NSString *APPhoneAddress(void) {
    static NSString *address;
    if (address) return address;
    void *library = dlopen("/usr/lib/libMobileGestalt.dylib", RTLD_NOW);
    CFStringRef (*copyAnswer)(CFStringRef) = library ? dlsym(library, "MGCopyAnswer") : NULL;
    address = (copyAnswer ? CFBridgingRelease(copyAnswer(CFSTR("BluetoothAddress"))) : nil) ?: @"";
    return address;
}
