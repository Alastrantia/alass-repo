#import "APStatus.h"
#import "APPods.h"
#import "APPopup.h"
#import "APResources.h"
#import "SpringBoardPrivate.h"
#include <notify.h>

// The SDK does not contain the header of this public Mac function.
typedef struct __CFUserNotification *CFUserNotificationRef;
CFUserNotificationRef CFUserNotificationCreate(CFAllocatorRef allocator, CFTimeInterval timeout,
                                               CFOptionFlags flags, SInt32 *error,
                                               CFDictionaryRef dictionary);
extern const CFStringRef kCFUserNotificationAlertHeaderKey, kCFUserNotificationAlertMessageKey,
    kCFUserNotificationDefaultButtonTitleKey;

enum { NoWarning = 101 };

// The alert that belongs to a level: below 20, 10 and 5 percent
static int WarningForLevel(int level) {
    return level <= 5 ? 5 : level <= 10 ? 10 : level <= 20 ? 20 : NoWarning;
}

@implementation APStatus {
    int _lastWarning;    // the user knows that the level is below this value
    BOOL _hasShownLevel; // the AirPods reported a level since they connected
}

- (void)start {
    _statusBarLevel = -1;
    _lastWarning = NoWarning;
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(podsDidChange) name:APPodsDidChange object:nil];
    [center addObserver:self
               selector:@selector(batteryDidChange)
                   name:APPodsBatteryDidChange
                 object:nil];
    [center addObserver:self selector:@selector(modeDidChange) name:APPodsModeDidChange object:nil];
    [center addObserver:self selector:@selector(channelDidClose) name:APPodsDidClose object:nil];
    int token;
    notify_register_dispatch(APPreferencesChanged, &token, dispatch_get_main_queue(),
                             ^(int t) { [self podsDidChange]; });
}

- (void)channelDidClose {
    _lastWarning = NoWarning;
    _hasShownLevel = NO;
    [self podsDidChange];
}

- (void)podsDidChange {
    APPods *pods = [APPods shared];
    int level = pods.isOpen && APPreference(@"bar", YES) ? pods.lowestLevel : -1;
    if (level == _statusBarLevel) return;
    _statusBarLevel = level;
    [[SB(SBStatusBarDataManager) sharedDataManager] _bluetoothBatteryChange];
}

- (void)batteryDidChange {
    APPods *pods = [APPods shared];
    int level = pods.lowestLevel;
    if (level < 0 || ([pods battery:APLeft].isCharging && [pods battery:APRight].isCharging))
        return;
    // The popup shows the first level after each connection. A second message is not necessary.
    BOOL isInPopup = !_hasShownLevel && APPreference(@"popup", YES);
    _hasShownLevel = YES;
    // The level can go up and down by one percent. Thus warn again only if it was above 25.
    if (level > 25) _lastWarning = NoWarning;
    int warning = WarningForLevel(level);
    if (warning >= _lastWarning) return;
    _lastWarning = warning;
    if (!isInPopup && APPreference(@"warn", YES)) [self warnAboutLevel:level];
}

- (void)warnAboutLevel:(int)level {
    NSString *name = [APPods shared].name ?: @"AirPods";
    NSDictionary *texts = @{
        (id)kCFUserNotificationAlertHeaderKey : APText(@"Low Battery"),
        (id)kCFUserNotificationAlertMessageKey :
            [NSString stringWithFormat:APText(@"%@: %d %% of battery remaining"), name, level],
        (id)kCFUserNotificationDefaultButtonTitleKey : APText(@"Dismiss"),
    };
    SInt32 error;
    CFUserNotificationRef alert =
        CFUserNotificationCreate(NULL, 0, 1, &error, (__bridge CFDictionaryRef)texts);
    if (alert) CFRelease(alert);
}

// The same kind of message that iOS shows for the ringer switch
- (void)modeDidChange {
    SpringBoard *springBoard = (id)[UIApplication sharedApplication];
    NSString *app = [[springBoard _accessibilityFrontMostApplication] displayIdentifier];
    NSArray *ownScreens = @[ @"com.apple.Preferences", @"dev.alass.airpods.app" ];
    BOOL isVisibleElsewhere = [APPopup isVisible] || [ownScreens containsObject:app ?: @""];
    if (isVisibleElsewhere || !APPreference(@"hud", YES)) return;
    NSString *key = APModeKey([APPods shared].mode);
    SBHUDView *view = [[SB(SBHUDView) alloc] initWithHUDViewLevel:1];
    [view setTitle:APText([@"short-" stringByAppendingString:key])];
    [view setImage:APImage([@"hud-" stringByAppendingString:key])];
    [[SB(SBHUDController) sharedHUDController] presentHUDView:view autoDismissWithDelay:1.3];
}

@end
