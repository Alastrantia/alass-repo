// Shows an app in a window of the Mac, in the size of an iPhone. Only for the screen tests.
// ALASS_SCREEN_HEIGHT selects the size: 480 points (iPhone 4 and 4S) or 568 points (iPhone 5).
#import <UIKit/UIKit.h>

CGFloat MacScreenHeight(void);
// Use it in place of window.rootViewController.
void MacScreenShow(UIWindow *window, UIViewController *root);
UIViewController *MacScreenRoot(void);
UIView *MacScreenView(void); // the area of the screen in the window
// A screen that supports only landscape turns the window when the app presents it. As on iOS 6, a
// request to open or close it has no effect while the last animation still runs.
NSData *MacScreenPicture(void); // a PNG
