#import "PRLSettings.h"
#import "PRLCore.h"
#import "PRLModel.h"
#import <Security/Security.h>

@implementation PRLSettings

// ---- for new chats ----

+ (NSString *)model {
    // The user selects a family. If there is a newer model, new chats use it.
    NSString *family = PRLSavedValue(@"family");
    for (PRLModel *model in [PRLModel all])
        if ([model.family isEqual:family]) return model.identifier;
    return [PRLModel standard].identifier;
}

+ (NSString *)effort {
    return PRLSavedValue(@"effort") ?: @"medium";
}

+ (void)setModel:(NSString *)model effort:(NSString *)effort {
    PRLSaveValue(@"family", [PRLModel modelWithIdentifier:model].family);
    PRLSaveValue(@"effort", effort);
}

+ (BOOL)usesSearch {
    return [PRLSavedValue(@"search") ?: @YES boolValue];
}

+ (void)setUsesSearch:(BOOL)usesSearch {
    PRLSaveValue(@"search", @(usesSearch));
}

+ (NSString *)instructions {
    return PRLSavedValue(@"instructions") ?: @"";
}

+ (void)setInstructions:(NSString *)instructions {
    PRLSaveValue(@"instructions", PRLTrimmed(instructions));
}

+ (int)textSize {
    return [PRLSavedValue(@"textSize") ?: @1 intValue];
}

+ (void)setTextSize:(int)textSize {
    PRLSaveValue(@"textSize", @(textSize));
}

// ---- the API key ----

static NSMutableDictionary *KeychainQuery(void) {
    return [@{
        (__bridge id)kSecClass : (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService : [[NSBundle mainBundle] bundleIdentifier] ?: @"parley",
        (__bridge id)kSecAttrAccount : @"API key",
    } mutableCopy];
}

// The tests on the Mac must not touch the keychain of the Mac.
#if !TARGET_OS_IPHONE || TARGET_OS_MACCATALYST

+ (NSString *)key {
    return PRLSavedValue(@"testKey");
}

+ (BOOL)setKey:(NSString *)key {
    PRLSaveValue(@"testKey", key);
    return YES;
}

#else

+ (NSString *)key {
    NSMutableDictionary *query = KeychainQuery();
    query[(__bridge id)kSecReturnData] = @YES;
    CFTypeRef data = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &data) != errSecSuccess) return nil;
    return [[NSString alloc] initWithData:CFBridgingRelease(data) encoding:NSUTF8StringEncoding];
}

+ (BOOL)setKey:(NSString *)key {
    NSMutableDictionary *query = KeychainQuery();
    SecItemDelete((__bridge CFDictionaryRef)query);
    if (!key.length) return YES;
    query[(__bridge id)kSecValueData] = [key dataUsingEncoding:NSUTF8StringEncoding];
    // A backup of the phone does not contain the key.
    query[(__bridge id)kSecAttrAccessible] =
        (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    return SecItemAdd((__bridge CFDictionaryRef)query, NULL) == errSecSuccess;
}

#endif

// ---- money ----

// "2026-12". monthsAgo is 0 or 1.
static NSString *Month(int monthsAgo) {
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar];
    NSDateComponents *parts = [calendar components:NSYearCalendarUnit | NSMonthCalendarUnit
                                          fromDate:[NSDate date]];
    NSInteger months = parts.year * 12 + parts.month - 1 - monthsAgo;
    return [NSString stringWithFormat:@"%d-%02d", (int)(months / 12), (int)(months % 12 + 1)];
}

+ (double)costOfMonth:(NSString *)month {
    return PRLNumber(PRLDictionary(PRLSavedValue(@"costs"))[month]);
}

+ (void)addCost:(double)cost {
    if (cost <= 0) return;
    NSMutableDictionary *costs = [PRLDictionary(PRLSavedValue(@"costs")) mutableCopy];
    costs[Month(0)] = @([self costOfMonth:Month(0)] + cost);
    PRLSaveValue(@"costs", costs);
}

+ (double)costThisMonth {
    return [self costOfMonth:Month(0)];
}

+ (double)costLastMonth {
    return [self costOfMonth:Month(1)];
}

@end
