// The look of the app: a notebook with a leather cover. Fonts, colours and buttons.
#import "ui/Alerts.h"
#import "ui/Gestures.h"
#import "ui/Pictures.h"

// Helvetica is for the app and the user. Palatino is for Claude.
#define PRLFont(points) [UIFont fontWithName:@"Helvetica" size:(points)]
#define PRLBoldFont(points) [UIFont fontWithName:@"Helvetica-Bold" size:(points)]
#define PRLSerifFont(points) [UIFont fontWithName:@"Palatino-Roman" size:(points)]
#define PRLSerifBoldFont(points) [UIFont fontWithName:@"Palatino-Bold" size:(points)]

#define PRLInk RGBColor(0x3b2a20)      // text on paper
#define PRLFadedInk RGBColor(0x7a6552) // less important text on paper
#define PRLRust RGBColor(0xa5482a)     // links, and text that you can touch
#define PRLCream RGBColor(0xfff3e4)    // text on leather
#define PRLStitchShadow                                                                            \
    [UIColor colorWithRed:.22 green:.07 blue:.02 alpha:.75] // above text on leather

extern const CGFloat PRLBarHeight; // 44

// A label on paper: the light comes from above, so the letters have a white lower edge.
UILabel *PRLPaperLabel(CGRect frame, UIFont *font, UIColor *color);

NSAttributedString *PRLPlaceholder(NSString *text, UIFont *font); // for a text field

// Buttons for the leather bar. Give a title or the name of a sign.
UIBarButtonItem *PRLBarButton(NSString *title, id target, SEL action);
UIBarButtonItem *PRLBarSign(NSString *sign, NSString *label, id target, SEL action);
UIBarButtonItem *PRLBackButton(NSString *title, id target, SEL action);

// A glossy button on paper, 44 points high.
UIButton *PRLBigButton(NSString *title, BOOL isLight, id target, SEL action);

// A short message that goes away without a touch.
void ShowNote(NSString *text, UIView *view);

@interface PRLSkin : NSObject
+ (void)apply; // sets the look of all navigation bars
@end

// The base of all screens: a page of paper below the leather bar.
@interface PRLViewController : UIViewController
@property (nonatomic, readonly) CGFloat pageHeight; // without the bar
- (void)addTornEdge; // what stays of the page before. Call it after you add the other views.
- (void)goBack;
@end

// A navigation controller that stays in portrait.
@interface PRLNavigation : UINavigationController
@end
