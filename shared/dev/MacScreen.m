#import "MacScreen.h"
#if TARGET_OS_MACCATALYST
#import <objc/runtime.h>

static const CGFloat StatusBarHeight = 20;
static UIView *phone; // the app is in this view
static UIViewController *host, *app, *landscape;

CGFloat MacScreenHeight(void) {
    return atoi(getenv("LINEN_SCREEN_HEIGHT") ?: "480");
}

UIViewController *MacScreenRoot(void) {
    return app;
}

UIView *MacScreenView(void) {
    return phone;
}

static void Add(UIViewController *screen) {
    [host addChildViewController:screen];
    screen.view.frame = phone.bounds;
    screen.view.autoresizingMask = 0;
    [phone addSubview:screen.view];
    [screen didMoveToParentViewController:host];
}

// A Mac app is like an iPad app, and its navigation bars are 50 points high. An iPhone has 44.
@interface UINavigationBar (MacScreen)
@end

@implementation UINavigationBar (MacScreen)
+ (void)load {
    typedef struct {
        double smallest, normal, largest;
    } Heights;
    Heights (^heights)(id, id, double) =
        ^(id bar, id item, double width) { return (Heights){44, 44, 44}; };
    SEL name = NSSelectorFromString(
        @"_layoutHeightsForNavigationItem:fittingWidth:"); // private, but only for tests
    method_setImplementation(class_getInstanceMethod(self, name),
                             imp_implementationWithBlock(heights));
}
@end

static void Turn(BOOL toLandscape) {
    CGFloat height = MacScreenHeight();
    phone.frame = toLandscape ? CGRectMake(0, 80, height, 320)
                              : CGRectMake(0, 80, 320, height - StatusBarHeight);
}

void MacScreenShow(UIWindow *window, UIViewController *root) {
    host = [UIViewController new];
    host.view.backgroundColor = [UIColor darkGrayColor];
    window.rootViewController = host;
    window.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    // iOS 6 does not estimate the heights of rows. Estimates give positions such as 44.14.
    [UITableView appearance].estimatedRowHeight = 0;
    [window makeKeyAndVisible];
    phone = [UIView new];
    phone.clipsToBounds = YES;
    [host.view addSubview:phone];
    Turn(NO);
    app = root;
    Add(app);
}

void MacScreenShowLandscape(UIViewController *screen) {
    [landscape willMoveToParentViewController:nil];
    [landscape.view removeFromSuperview];
    [landscape removeFromParentViewController];
    landscape = screen;
    app.view.hidden = screen != nil;
    Turn(screen != nil);
    if (screen) Add(screen);
}

NSData *MacScreenPicture(void) {
    UIGraphicsBeginImageContextWithOptions(phone.bounds.size, YES, 2);
    [phone drawViewHierarchyInRect:phone.bounds afterScreenUpdates:YES];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return UIImagePNGRepresentation(image);
}

#endif
