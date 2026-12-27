// A page in the app switcher, next to the music controls, with one round button for each noise
// mode.
#import <UIKit/UIKit.h>
@class APPods;

@interface APSwitcherPage : UIView
- (void)showPods:(APPods *)pods;
@end
