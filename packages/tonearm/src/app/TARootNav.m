// The root navigation controller of the window. It stays in portrait on each screen. Cover Flow is
// presented above it in landscape.
#import "TARootNav.h"

@implementation TARootNav
- (BOOL)shouldAutorotate {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}

- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation {
    return UIInterfaceOrientationPortrait;
}
@end
