// The segmented control made of metal.
#import <UIKit/UIKit.h>

@interface TASegments : UIControl
- (instancetype)initWithItems:(NSArray *)titles width:(CGFloat)width;
@property (nonatomic) NSInteger index; // the selected segment
@end
