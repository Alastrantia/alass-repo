// Shows the state outside of the popup: the battery in the status bar, an alert when it is low, and
// a short message when the user changes the mode on the AirPods.
#import <Foundation/Foundation.h>

@interface APStatus : NSObject
@property (nonatomic, readonly) int statusBarLevel; // percent, or -1: show nothing
- (void)start;
@end
