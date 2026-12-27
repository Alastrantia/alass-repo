#import "PRLCore.h"

void PRLMain(dispatch_block_t work) {
    dispatch_async(dispatch_get_main_queue(), work);
}

void PRLBackground(dispatch_block_t work) {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), work);
}

NSString *PRLDataPath(NSString *name) {
    NSString *home = NSHomeDirectory();
#ifdef ALASS_DEV
    // Tests on the Mac keep their files out of the real home folder.
    const char *testHome = getenv("ALASS_HOME");
    if (testHome) home = @(testHome);
#endif
    // An app from a .deb has no home folder of its own. So the name of the app is part of the path.
    NSString *app = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleName"] ?: @"Parley";
    NSString *path = [NSString stringWithFormat:@"%@/Library/%@/%@", home, app, name];
    [[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    return path;
}

static NSMutableDictionary *SavedValues(void) {
    static NSMutableDictionary *values;
    if (!values) {
        NSData *data = [NSData dataWithContentsOfFile:PRLDataPath(@"settings.json")];
        values = [PRLDictionary(PRLJSONObject(data)) mutableCopy];
    }
    return values;
}

id PRLSavedValue(NSString *key) {
    return SavedValues()[key];
}

void PRLSaveValue(NSString *key, id value) {
    [SavedValues() setValue:value forKey:key];
    [PRLJSONData(SavedValues()) writeToFile:PRLDataPath(@"settings.json") atomically:YES];
}

NSString *PRLString(id value) {
    return [value isKindOfClass:[NSString class]] ? value : @"";
}

NSDictionary *PRLDictionary(id value) {
    return [value isKindOfClass:[NSDictionary class]] ? value : @{};
}

NSArray *PRLArray(id value) {
    return [value isKindOfClass:[NSArray class]] ? value : @[];
}

double PRLNumber(id value) {
    return [value isKindOfClass:[NSNumber class]] ? [value doubleValue] : 0;
}

NSData *PRLJSONData(id object) {
    return [NSJSONSerialization dataWithJSONObject:object options:0 error:NULL];
}

id PRLJSONObject(NSData *data) {
    return data ? [NSJSONSerialization JSONObjectWithData:data
                                                  options:NSJSONReadingAllowFragments
                                                    error:NULL]
                : nil;
}

NSString *PRLStart(NSString *text, NSUInteger length) {
    if (text.length <= length) return text ?: @"";
    NSRange last = [text rangeOfComposedCharacterSequenceAtIndex:length];
    return [text substringToIndex:last.location];
}

NSString *PRLTrimmed(NSString *text) {
    return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}
