// The turntable page of the player: the record turns, and the arm shows the position in the song.
#import "TASkin.h"

CGFloat TADeckHeight(void); // the space in the player between the title bar and the key plate

@interface TADeck : UIView
+ (void)preparePictures; // takes some time; call it in the background, before you make a deck
@property (nonatomic, copy) void (^onToggle)(void);          // the arm was put down off the record
@property (nonatomic, copy) void (^onSeek)(double fraction); // the arm was put down on the record
- (void)setCover:(UIImage *)cover;                           // the label of the record
- (BOOL)isOnRecord:(CGPoint)point;
// Move one frame. speed is the engine speed, fraction is the position in the song (negative: the
// arm is at rest).
- (void)tick:(double)seconds speed:(float)speed fraction:(double)fraction;
@end

// Draw a picture with 2 pixels for each point.
UIImage *TARenderImage(CGSize size, BOOL opaque, dispatch_block_t draw);
