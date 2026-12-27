// Shows an app in a window of the Mac, in the size of an iPhone. Only for the screen tests.
// ALASS_SCREEN_HEIGHT selects the size: 480 points (iPhone 4 and 4S) or 568 points (iPhone 5).
#import <UIKit/UIKit.h>

CGFloat MacScreenHeight(void);
// Use it in place of window.rootViewController.
void MacScreenShow(UIWindow *window, UIViewController *root);
UIViewController *MacScreenRoot(void);
UIView *MacScreenView(void); // the area of the screen in the window
// Turns the screen to landscape and shows a different screen there. nil turns it back.
void MacScreenShowLandscape(UIViewController *screen);
NSData *MacScreenPicture(void); // a PNG
