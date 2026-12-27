// The special rows on the AirPods pages.
#import "PreferencesPrivate.h"

// The noise control, as wide as the page, with the name of the mode below it.
@interface APModeCell : PSTableCell
+ (CGFloat)height;
@end

// A slider with a word at each end. The specifier gives the setting and the words (keys below).
@interface APSliderCell : PSTableCell
+ (CGFloat)height;
@end
extern NSString *const APCellSetting;    // NSNumber, an APSetting
extern NSString *const APCellLeftText;   // NSString
extern NSString *const APCellRightText;  // NSString
extern NSString *const APCellIsReversed; // NSNumber, YES: the left end is 100
