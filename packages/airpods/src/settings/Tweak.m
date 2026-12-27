// The part of the tweak in Settings: it adds a row for the AirPods below the Bluetooth row.
#import "APModel.h"
#import "APPages.h"
#import "APResources.h"
#import "Hook.h"
#include <notify.h>

@interface APEntry : NSObject
@property (nonatomic, weak) PSListController *mainPage;
@property (nonatomic, readonly) PSSpecifier *row;
- (PSSpecifier *)makeRowForAddress:(NSString *)address name:(NSString *)name;
@end

@implementation APEntry {
    NSString *_shownLevel;
}

- (PSSpecifier *)makeRowForAddress:(NSString *)address name:(NSString *)name {
    APPods *pods = [APPods shared];
    if (!pods.isOpen) {
        pods.address = address;
        pods.product = [APModel productOfAddress:address];
        pods.name = name;
    }
    _row = [PSSpecifier preferenceSpecifierNamed:pods.name ?: @"AirPods"
                                          target:self
                                             set:NULL
                                             get:@selector(levelText:)
                                          detail:[APMainPage class]
                                            cell:PSLinkListCell
                                            edit:Nil];
    [_row setProperty:@"AirPods" forKey:@"id"];
    if (APImage(@"icon")) [_row setProperty:APImage(@"icon") forKey:@"iconImage"];
    return _row;
}

- (NSString *)levelText:(PSSpecifier *)row {
    APPods *pods = [APPods shared];
    BOOL isKnown = pods.isOpen && pods.lowestLevel >= 0;
    return isKnown ? [NSString stringWithFormat:@"%d %%", pods.lowestLevel] : @"";
}

- (void)podsDidChange {
    NSString *level = [self levelText:nil];
    if (!_row || [level isEqual:_shownLevel]) return;
    _shownLevel = level;
    _row.name = [APPods shared].name ?: _row.name;
    [_mainPage reloadSpecifier:_row];
}

@end

static APEntry *entry;

static NSArray *(*originalSpecifiers)(id, SEL);
static NSArray *Specifiers(PSListController *self, SEL selector) {
    NSArray *rows = originalSpecifiers(self, selector);
    if (!rows.count || (entry.row && [rows containsObject:entry.row])) return rows;
    NSString *name = nil;
    NSString *address = [APModel lastUsedAddress:&name];
    if (!address) return rows; // no AirPods are paired with this phone
    NSUInteger bluetooth =
        [rows indexOfObjectPassingTest:^BOOL(PSSpecifier *row, NSUInteger index, BOOL *stop) {
            return [row.identifier isEqual:@"Bluetooth"];
        }];
    if (bluetooth == NSNotFound) return rows;

    entry.mainPage = self;
    NSMutableArray *newRows = [rows mutableCopy];
    [newRows insertObject:[entry makeRowForAddress:address name:name] atIndex:bluetooth + 1];
    // The page reads its variable directly, so put the new list there. The page releases it later,
    // but it does not use ARC. Thus keep one reference for it.
    Ivar variable =
        class_getInstanceVariable(NSClassFromString(@"PSListController"), "_specifiers");
    object_setIvar(self, variable, (__bridge id)CFBridgingRetain(newRows));
    return newRows;
}

__attribute__((constructor)) static void Start(void) {
    @autoreleasepool {
        originalSpecifiers =
            (void *)HookMethod(@"PrefsListController", @selector(specifiers), (IMP)Specifiers);
        if (!originalSpecifiers) return;
        entry = [APEntry new];
        [[NSNotificationCenter defaultCenter] addObserver:entry
                                                 selector:@selector(podsDidChange)
                                                     name:APPodsDidChange
                                                   object:nil];
        [[APPods shared] start];
    }
}
