// The app delegate and main().
#import "PRLChatVC.h"
#import "PRLChatsVC.h"
#import "PRLCore.h"
#import "PRLKeyVC.h"
#import "PRLSettings.h"
#import "PRLSettingsVC.h"
#import "PRLSkin.h"
#if TARGET_OS_MACCATALYST
#import "dev/MacScreen.h" // the screen tests
#endif

@interface PRLApp : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation PRLApp {
    PRLNavigation *_navigation;
}

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)options {
    application.statusBarStyle = UIStatusBarStyleBlackOpaque;
    [PRLSkin apply];
    // The app opens with a new chat. The list of chats is one step back.
    PRLViewController *first = [PRLSettings key]
                                   ? [[PRLChatVC alloc] initWithChat:[[PRLStore shared] newChat]]
                                   : [PRLKeyVC new];
    _navigation = [PRLNavigation new];
    _navigation.viewControllers = @[ [PRLChatsVC new], first ];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
#if TARGET_OS_MACCATALYST
    MacScreenShow(self.window, _navigation);
#else
    self.window.rootViewController = _navigation;
    [self.window makeKeyAndVisible];
#endif
    // The settings need a moment to open, so make them before the user asks for them.
    [[PRLSettingsVC shared] performSelector:@selector(prepare) withObject:nil afterDelay:2];
    UILocalNotification *note = options[UIApplicationLaunchOptionsLocalNotificationKey];
    if (note) [self openChatOf:note];
    return YES;
}

// The user touched the message "Claude: …" outside of the app.
- (void)application:(UIApplication *)application
    didReceiveLocalNotification:(UILocalNotification *)note {
    if (application.applicationState != UIApplicationStateActive) [self openChatOf:note];
}

- (void)openChatOf:(UILocalNotification *)note {
    PRLViewController *top = (id)_navigation.topViewController;
    NSString *identifier = note.userInfo[@"chat"];
    if ([top isKindOfClass:[PRLChatVC class]] &&
        [[(PRLChatVC *)top chat].identifier isEqual:identifier])
        return;
    for (PRLChat *chat in [[PRLStore shared] chats])
        if ([chat.identifier isEqual:identifier])
            _navigation.viewControllers =
                @[ _navigation.viewControllers[0], [[PRLChatVC alloc] initWithChat:chat] ];
}

- (void)applicationDidBecomeActive:(UIApplication *)application {
    [application cancelAllLocalNotifications];
}

@end

int main(int argc, char **argv) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, @"PRLApp");
    }
}
