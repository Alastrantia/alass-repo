// The app: the AirPods page of the Settings app, with its own icon on the home screen.
#import "APPages.h"
#if TARGET_OS_MACCATALYST
#import "dev/MacScreen.h" // the screen tests
#endif

@interface APApp : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation APApp

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)options {
    [[APPods shared] start];
    UINavigationController *navigation =
        [[UINavigationController alloc] initWithRootViewController:[APMainPage new]];
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
#if TARGET_OS_MACCATALYST
    navigation.navigationBar.translucent = NO;
    MacScreenShow(self.window, navigation);
#else
    self.window.rootViewController = navigation;
    [self.window makeKeyAndVisible];
#endif
    return YES;
}

// The hub has room for some programs only, and an app in the background needs no values.
- (void)applicationDidEnterBackground:(UIApplication *)application {
    [[APPods shared] stop];
}

- (void)applicationWillEnterForeground:(UIApplication *)application {
    [[APPods shared] start];
}

@end

int main(int argc, char **argv) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, @"APApp");
    }
}
