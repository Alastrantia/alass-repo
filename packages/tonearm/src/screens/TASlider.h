// The slider of the player, for the position in the song and for the volume.
#import "TASkin.h"

@interface TASlider : UIControl
@property (nonatomic) float value; // 0 to 1
// Insets of the area where a touch counts. A negative inset makes the area larger.
@property (nonatomic) UIEdgeInsets reach;
// The same for a touch near the knob.
@property (nonatomic) UIEdgeInsets grab;
@property (nonatomic, readonly) BOOL dragging;
@property (nonatomic, readonly) UIImageView *knob;
// The arguments are image names. cap is the width of the fixed ends of the two track images.
- (instancetype)initWithFrame:(CGRect)frame
                          min:(NSString *)leftTrack
                          max:(NSString *)rightTrack
                         knob:(NSString *)knobName
                          cap:(CGFloat)cap;
- (void)placeParts; // call this after you change the frame
@end
