// A sheet with two wheels: the model, and how long Claude thinks. It also shows the price.
#import <UIKit/UIKit.h>

@interface PRLModelSheet : UIView

// `cost` is the cost of the chat until now, or a negative number if there is no chat.
+ (void)showIn:(UIView *)view
         model:(NSString *)model
        effort:(NSString *)effort
          cost:(double)cost
          done:(void (^)(NSString *model, NSString *effort))done;

@end

NSString *PRLEffortName(NSString *effort); // "xhigh" gives "Very long"
NSString *PRLCostText(double cost);        // "$0.12", or "less than $0.01"
