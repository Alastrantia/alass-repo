// The batteries: the left bud, the right bud and the case. Each one stands on a glass battery.
#import <UIKit/UIKit.h>
@class APPods;

@interface APStage : UIView
@property (nonatomic) BOOL isOnLightPage; // use dark text (Settings)
+ (CGFloat)height;
- (void)showPods:(APPods *)pods animated:(BOOL)animated; // animated: the batteries fill up
@end

// A centered label with the engraved shadow of iOS 6.
UILabel *APMakeLabel(UIFont *font, UIColor *color, UIColor *shadowColor, CGFloat shadowOffset);
