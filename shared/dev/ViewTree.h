// A list of all visible views, for the design checks in tests/common/design_rules.py.
#import <UIKit/UIKit.h>

// The first visible view for which the block returns YES. Views in front come first.
id FindView(BOOL (^matches)(UIView *view));

// The frame of the view on the screen.
CGRect FrameOnScreen(UIView *view);

// One dictionary for each view:
//   class, parent   names of the classes
//   frame, visible  x, y, width, height on the screen; "visible" is the part that is not cut off
//   alpha
//   label           the title or the accessibility label
//   text, font, size, color, cut   for a UILabel; "cut" means that the text has no room
//   covered         a different view lies over the text
//   image, room, stretches         for a UIImageView: the size of the picture and of the view
//   touch           for a control: width and height of the area that reacts to a finger
//   inBar           for a control: it is in a navigation bar
NSArray *ViewTree(void);
