// The sheet that comes up from the bottom of the screen when AirPods connect.
#import <Foundation/Foundation.h>
@class APPods;

@interface APPopup : NSObject
+ (void)showPods:(APPods *)pods;
+ (void)updateWithPods:(APPods *)pods; // does nothing if the sheet is not visible
+ (void)dismiss;
+ (BOOL)isVisible;
@end
