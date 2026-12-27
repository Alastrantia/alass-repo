// The third page of the player: two VU meters, left and right.
#import "TASkin.h"

@interface TAMeters : UIView
// Move the needles for one frame. left and right are RMS levels from 0 to 1.
- (void)tick:(double)seconds left:(float)left right:(float)right;
@end
