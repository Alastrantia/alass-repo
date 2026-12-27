// The look of the app: fonts, colours, images and small helpers.
// It also imports the other skin headers, so one import gives all controls.
#import "TAPlayer.h"
#import "ui/Alerts.h"
#import "ui/Gestures.h"
#import "ui/Pictures.h"

// Fonts. See DESIGN.md for the sizes. TAHand is the hand on the cassette label.
#define TAFont(s) ([UIFont fontWithName:@"Helvetica" size:(s)])
#define TABold(s) ([UIFont fontWithName:@"Helvetica-Bold" size:(s)])
#define TAHand(s) ([UIFont fontWithName:@"MarkerFelt-Thin" size:(s)])

// The two rooms: silver (library) and black (player). See DESIGN.md.
#define TASilver RGBColor(0xe9eaec)
#define TAInk RGBColor(0x3f4144)
#define TAInk2 RGBColor(0x66696d)
#define TALift ([UIColor whiteColor])

// The title to show for a track. Sets *artist to the line below it.
NSString *TAShown(TATrack *track, NSString **artist);

// A colour that repeats the picture as a tile.
UIColor *TAPattern(NSString *name);

@interface TASkin : NSObject
+ (void)apply;           // set the look of all navigation bars
+ (void)preparePictures; // decode the pictures before the first use; call it in the background
@end

#import "TAButtons.h"
#import "TASegments.h"
#import "TAToast.h"
#import "TACoverView.h"
#import "TARows.h"
#import "TAViewController.h"
