// The app delegate and main(): start the app, and react to rotation and to app events.
#import "TAFlowCovers.h"
#import "TARootNav.h"
#import "TAScreens.h"

// The last object in the responder chain. Headphone buttons, the lock screen and the multitasking
// bar arrive here, on each screen.
@interface TAApplication : UIApplication
@end
@implementation TAApplication
- (void)remoteControlReceivedWithEvent:(UIEvent *)event {
    [[TAPlayer shared] remote:event];
}
@end

static UINavigationController *gRoot;
#if TARGET_OS_MACCATALYST
#import "dev/MacScreen.h" // the screen tests
#endif

@interface TAApp : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation TAApp {
    TARootNav *_root;
}

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)options {
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{
        @"soundCheck" : @YES,
        @"autoplay" : @YES,
        @"vinylStop" : @YES,
        @"autoDownload" : @YES
    }];
    application.statusBarStyle = UIStatusBarStyleBlackOpaque;
    [TASkin apply];
    [[TAPlayer shared] restoreSession];
    [self showWindow];
    [application beginReceivingRemoteControlEvents];
    [self observeEvents];
    // Continue the downloads a little later, so that the start of the app stays fast.
    [[TADownloads shared] performSelector:@selector(resumePending) withObject:nil afterDelay:2];
    [self libraryChanged];
    return YES;
}

- (void)showWindow {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    _root = [[TARootNav alloc] initWithRootViewController:[TATabs new]];
    _root.navigationBarHidden = YES;
    gRoot = _root;
#if TARGET_OS_MACCATALYST
    MacScreenShow(self.window, _root);
#else
    self.window.rootViewController = _root;
    [self.window makeKeyAndVisible];
#endif
    // Select the tab only now. A navigation controller that loads outside the window leaves space
    // for a second status bar.
    [(TATabs *)_root.viewControllers[0] select:[TALibrary shared].songs.count ? 1 : 0];
}

- (void)observeEvents {
    [[UIDevice currentDevice] beginGeneratingDeviceOrientationNotifications];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(deviceTurned)
                   name:UIDeviceOrientationDidChangeNotification
                 object:nil];
    [center addObserver:self selector:@selector(showProblem:) name:@"TAProblem" object:nil];
    [center addObserver:self selector:@selector(libraryChanged) name:TALibraryChanged object:nil];
}

// Make the pictures of new covers now, so that Cover Flow never has to wait for them.
- (void)libraryChanged {
    SEL prepare = @selector(prepareCoverFlow);
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:prepare object:nil];
    [self performSelector:prepare withObject:nil afterDelay:3];
}

- (void)prepareCoverFlow {
    [TAFlowCovers prepare:[TALibrary shared].albums];
}

- (void)showProblem:(NSNotification *)note {
    [TAToast show:[NSString
                      stringWithFormat:@"%@: %@", note.userInfo[@"title"], note.userInfo[@"text"]]];
}

// Landscape shows Cover Flow. Portrait closes it. Flat and upside down change nothing.
- (void)deviceTurned {
    UIDeviceOrientation orientation = [UIDevice currentDevice].orientation;
    BOOL isActive = [UIApplication sharedApplication].applicationState == UIApplicationStateActive;
    if (UIDeviceOrientationIsLandscape(orientation) && isActive) [_root showCoverFlow:YES];
    if (orientation == UIDeviceOrientationPortrait) [_root showCoverFlow:NO];
}

// The user can turn the phone while a different app is in front.
- (void)applicationDidBecomeActive:(UIApplication *)application {
    [self deviceTurned];
}

- (void)applicationDidEnterBackground:(UIApplication *)application {
    [[TAPlayer shared] saveSession];
    [[TALibrary shared] saveNow];
}

- (void)applicationWillTerminate:(UIApplication *)application {
    [self applicationDidEnterBackground:application];
}
@end

void TAOpenNowPlaying(void) {
    UINavigationController *root = gRoot;
    if (![TAPlayer shared].track || [root.topViewController isKindOfClass:[TANowVC class]]) return;
    [root pushViewController:[TANowVC shared] animated:YES];
}

int main(int argc, char **argv) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, @"TAApplication", @"TAApp");
    }
}
