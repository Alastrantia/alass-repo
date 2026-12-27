// The keys and icon buttons.
#import <UIKit/UIKit.h>

typedef enum { TAKeyPlain, TAKeyDone, TAKeyBack, TAKeyDark, TAKeyDarkBack } TAKeyStyle;

// A button that also reacts around its picture, up to about 46 x 46 pt.
@interface TAKeyButton : UIButton
@end

UIButton *TAKey(NSString *title, TAKeyStyle style, id target, SEL action); // 31 pt high key
UIBarButtonItem *TABarKey(NSString *title, TAKeyStyle style, id target, SEL action);

// A button with a picture only. With no `down` picture, it glows when a finger touches it.
UIButton *TAIcon(NSString *name, NSString *down, CGRect frame, id target, SEL action);
