// Loads the pictures of an app, and makes the usual parts of a screen with them.
#import <UIKit/UIKit.h>

// Pictures of the app, without "@2x.png". Both functions can run on each thread.
UIImage *Picture(NSString *name);     // decoded, and kept in memory
UIImage *LoadPicture(NSString *name); // not kept, for a picture that is used once

// Decodes the pictures before the first use. Call it in the background. It skips pictures that are
// larger than `largestArea` (width x height in points) and the pictures for the start of the app.
void PreparePictures(CGFloat largestArea);

// A picture that stretches in the middle and keeps its edges.
UIImage *StretchedPicture(NSString *name, CGFloat top, CGFloat left, CGFloat bottom, CGFloat right);

// A label with a transparent background and one line.
UILabel *MakeLabel(CGRect frame, UIFont *font, UIColor *color, UIColor *shadow, CGFloat shadowY);

UIColor *RGBColor(unsigned value); // 0xRRGGBB

CGFloat AppHeight(void); // below the status bar: 460 (iPhone 4 and 4S) or 548 (iPhone 5)
