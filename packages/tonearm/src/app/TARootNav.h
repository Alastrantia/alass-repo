// The root navigation controller of the window. It stays in portrait, and shows Cover Flow above it.
#import <UIKit/UIKit.h>

@interface TARootNav : UINavigationController
- (void)showCoverFlow:(BOOL)wanted; // correct at all times, also during an animation
@end
