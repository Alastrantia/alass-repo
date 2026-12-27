// The basic helpers from TACore.h: notification names, threads, errors, file paths, the clock
// format and the preferences.
#import "TACore.h"

NSString *const TALibraryChanged = @"TALibraryChanged";
NSString *const TADownloadsChanged = @"TADownloadsChanged";
NSString *const TAPlayerChanged = @"TAPlayerChanged";

void TABackground(dispatch_block_t work) {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), work);
}
void TAMain(dispatch_block_t work) {
    dispatch_async(dispatch_get_main_queue(), work);
}
NSError *TAError(NSString *message) {
    return [NSError errorWithDomain:@"Tonearm"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey : message ?: @"Unknown error"}];
}

// The path of `subpath` in the Documents or Caches folder. Makes the parent folders.
static NSString *PathIn(NSSearchPathDirectory directory, NSString *subpath) {
    NSString *root = NSSearchPathForDirectoriesInDomains(directory, NSUserDomainMask, YES)[0];
    // An app from a .deb is in /Applications and has no folder of its own: Documents would be the
    // folder that all these apps share. So make one.
    NSString *bundle = [NSBundle mainBundle].bundlePath;
    if ([bundle hasPrefix:@"/Applications/"]) {
        NSString *name = bundle.lastPathComponent.stringByDeletingPathExtension;
        root =
            [NSString stringWithFormat:@"/var/mobile/Library/%@/%@", name, root.lastPathComponent];
    }
    // LINEN_HOME: test runs on the Mac keep their files out of the real home folder.
    const char *testHome = getenv("LINEN_HOME");
    if (testHome)
        root = [@(testHome) stringByAppendingPathComponent:directory == NSDocumentDirectory
                                                               ? @"Documents"
                                                               : @"Caches"];
    NSString *path = [root stringByAppendingPathComponent:subpath];
    [[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    return path;
}
NSString *TADocs(NSString *subpath) {
    return PathIn(NSDocumentDirectory, subpath);
}
NSString *TACaches(NSString *subpath) {
    return PathIn(NSCachesDirectory, [@"Tonearm" stringByAppendingPathComponent:subpath]);
}

NSString *TAClock(double seconds) {
    int total = seconds > 0 ? (int)seconds : 0;
    if (total >= 3600)
        return
            [NSString stringWithFormat:@"%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60];
    return [NSString stringWithFormat:@"%d:%02d", total / 60, total % 60];
}
// Reads "m:ss" or "h:mm:ss". Returns 0 for any other text.
int TASecondsFromClock(NSString *text) {
    NSArray *parts = [text componentsSeparatedByString:@":"];
    if (parts.count < 2 || parts.count > 3) return 0;
    int total = 0;
    for (NSString *part in parts) {
        if (!part.length ||
            [part rangeOfCharacterFromSet:[NSCharacterSet decimalDigitCharacterSet].invertedSet]
                .length)
            return 0;
        total = total * 60 + part.intValue;
    }
    return total;
}

BOOL TAPref(NSString *key) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:key];
}
void TASetPref(NSString *key, BOOL on) {
    [[NSUserDefaults standardUserDefaults] setBool:on forKey:key];
    [[NSUserDefaults standardUserDefaults] synchronize];
}
