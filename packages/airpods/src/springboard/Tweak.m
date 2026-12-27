// The part of the tweak in SpringBoard: it makes the objects and changes some methods.
#import "APConnection.h"
#import "APMusic.h"
#import "APPods.h"
#import "APPopup.h"
#import "APStatus.h"
#import "APSwitcherPage.h"
#import "Hook.h"
#import "SpringBoardPrivate.h"

static APConnection *connection;
static APMusic *music;
static APStatus *status;
static APSwitcherPage *switcherPage;

// ---- the status bar: SpringBoard asks if the headphones report their battery, and the level ----

static BOOL (*originalCanReportBattery)(id, SEL);
static BOOL CanReportBattery(id self, SEL selector) {
    return status.statusBarLevel >= 0 || originalCanReportBattery(self, selector);
}

static int (*originalBatteryLevel)(id, SEL);
static int BatteryLevel(id self, SEL selector) {
    const int maximum = 255; // the scale of the status bar
    if (status.statusBarLevel < 0) return originalBatteryLevel(self, selector);
    return status.statusBarLevel * maximum / 100;
}

// ---- the home button closes the popup ----

static BOOL (*originalClickedMenuButton)(id, SEL);
static BOOL ClickedMenuButton(id self, SEL selector) {
    if (![APPopup isVisible]) return originalClickedMenuButton(self, selector);
    [APPopup dismiss];
    return YES;
}

// ---- the music ----

static void (*originalPlayingDidChange)(id, SEL);
static void PlayingDidChange(id self, SEL selector) {
    originalPlayingDidChange(self, selector);
    // `isPlaying` still has the old value now.
    SEL action = @selector(playbackDidChange);
    [NSObject cancelPreviousPerformRequestsWithTarget:connection selector:action object:nil];
    [connection performSelector:action withObject:nil afterDelay:.2];
}

// ---- the app switcher: one more page after the two pages of iOS (music, volume) ----

static const int PagesOfSystem = 2;

static NSArray *(*originalSwitcherViews)(id, SEL);
static NSArray *SwitcherViews(id self, SEL selector) {
    NSArray *views = originalSwitcherViews(self, selector);
    APPods *pods = [APPods shared];
    if (!pods.isOpen || pods.modes.count < 2 || !views.count) return views;
    if (!switcherPage) switcherPage = [[APSwitcherPage alloc] initWithFrame:[views[0] frame]];
    switcherPage.bounds = [views[0] bounds];
    [switcherPage showPods:pods];
    return [views arrayByAddingObject:switcherPage];
}

// iOS crashes if it gets the index of a page that it does not know.
static void (*originalPageDidAppear)(id, SEL, int);
static void PageDidAppear(id self, SEL selector, int index) {
    if (index < PagesOfSystem) originalPageDidAppear(self, selector, index);
}

static void (*originalPageDidDisappear)(id, SEL, int);
static void PageDidDisappear(id self, SEL selector, int index) {
    if (index < PagesOfSystem) originalPageDidDisappear(self, selector, index);
}

// ---- update what is visible ----

@interface APScreen : NSObject
@end

@implementation APScreen {
    NSString *_shown; // describes what the screen shows now
}

- (void)start {
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(update) name:APPodsDidChange object:nil];
}

// Most packets do not change anything that is visible. Draw only if something is different.
- (void)update {
    APPods *pods = [APPods shared];
    NSMutableString *values =
        [NSMutableString stringWithFormat:@"%d %@ %d %@", pods.isOpen, pods.name, pods.mode,
                                          [pods.modes componentsJoinedByString:@","]];
    for (APBatteryPart part = 0; part < APBatteryCount; part++) {
        APBattery battery = [pods battery:part];
        [values appendFormat:@" %d%d%d%d", battery.isKnown, battery.isConnected, battery.isCharging,
                             battery.level];
    }
    if ([values isEqual:_shown]) return;
    _shown = values;
    [APPopup updateWithPods:pods];
    if (switcherPage.window) [switcherPage showPods:pods];
}

@end

static APScreen *screen;

#define HOOK(original, className, methodName, function)                                            \
    original = (void *)HookMethod(className, @selector(methodName), (IMP)function)

__attribute__((constructor)) static void Start(void) {
    @autoreleasepool {
        HOOK(originalCanReportBattery, @"SBBluetoothController", canReportBatteryLevel,
             CanReportBattery);
        HOOK(originalBatteryLevel, @"SBBluetoothController", batteryLevel, BatteryLevel);
        HOOK(originalClickedMenuButton, @"SBUIController", clickedMenuButton, ClickedMenuButton);
        HOOK(originalPlayingDidChange, @"SBMediaController", _nowPlayingAppIsPlayingDidChange,
             PlayingDidChange);
        HOOK(originalSwitcherViews, @"SBNowPlayingBar", views, SwitcherViews);
        HOOK(originalPageDidAppear, @"SBNowPlayingBar", viewAtIndexDidAppear:, PageDidAppear);
        HOOK(originalPageDidDisappear, @"SBNowPlayingBar", viewAtIndexDidDisappear:,
             PageDidDisappear);
    }
    // SpringBoard is not complete yet. Continue when it is.
    dispatch_async(dispatch_get_main_queue(), ^{
        status = [APStatus new];
        [status start];
        music = [APMusic new];
        [music start];
        screen = [APScreen new];
        [screen start];
        connection = [APConnection new];
        [connection start];
    });
}
