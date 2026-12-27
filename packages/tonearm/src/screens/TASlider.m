// The slider of the player, for the position in the song and for the volume.
#import "TASlider.h"

static const CGFloat kKnobSlack = 4; // the centre of the knob can go this far past its half width

@implementation TASlider {
    UIImageView *_leftTrack, *_rightTrack;
    CGFloat _grabOffset; // from the centre of the knob to the finger
}

- (instancetype)initWithFrame:(CGRect)frame
                          min:(NSString *)leftTrack
                          max:(NSString *)rightTrack
                         knob:(NSString *)knobName
                          cap:(CGFloat)cap {
    if ((self = [super initWithFrame:frame])) {
        _rightTrack =
            [[UIImageView alloc] initWithImage:StretchedPicture(rightTrack, 0, cap, 0, cap)];
        [self addSubview:_rightTrack];
        _leftTrack =
            [[UIImageView alloc] initWithImage:StretchedPicture(leftTrack, 0, cap, 0, cap)];
        [self addSubview:_leftTrack];
        _knob = [[UIImageView alloc] initWithImage:Picture(knobName)];
        [self addSubview:_knob];
        _reach = _grab = UIEdgeInsetsMake(-8, -10, -8, -10);
        for (UIView *part in self.subviews)
            part.userInteractionEnabled = NO;
        [self placeParts];
    }
    return self;
}

// How far the centre of the knob stays from each end of the slider.
- (CGFloat)knobInset {
    return _knob.image.size.width / 2 - kKnobSlack;
}

- (void)placeParts {
    CGFloat width = self.bounds.size.width;
    CGFloat height = _rightTrack.image.size.height;
    CGFloat y = roundf((self.bounds.size.height - height) / 2);
    CGFloat inset = [self knobInset];
    // Whole pixels: while a song plays, the knob moves by less than a pixel each time.
    CGFloat x = roundf((inset + (width - 2 * inset) * _value) * 2) / 2;
    if (x == _knob.center.x && width == _rightTrack.frame.size.width) return;
    _rightTrack.frame = CGRectMake(0, y, width, height);
    _leftTrack.frame = CGRectMake(0, y, MAX(10, x), height);
    _knob.center = CGPointMake(x, self.bounds.size.height / 2 + 0.5);
}

- (void)setValue:(float)value {
    value = MAX(0, MIN(1, value));
    if (value == _value || value != value) return; // value != value: not a number
    _value = value;
    [self placeParts];
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(UIEdgeInsetsInsetRect(self.bounds, _reach), point) ||
           (fabs(point.x - _knob.center.x) < 24 &&
            CGRectContainsPoint(UIEdgeInsetsInsetRect(self.bounds, _grab), point));
}

- (void)followTouch:(UITouch *)touch {
    CGFloat inset = [self knobInset];
    self.value = ([touch locationInView:self].x - _grabOffset - inset) /
                 (self.bounds.size.width - 2 * inset);
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    _dragging = YES;
    // A touch on the knob keeps its distance, so the knob does not jump. A touch on the track
    // moves the knob to the finger.
    CGFloat distance = [touch locationInView:self].x - _knob.center.x;
    _grabOffset = fabs(distance) < 26 ? distance : 0;
    [self followTouch:touch];
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self followTouch:touch];
    return YES;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    _dragging = NO;
    [self sendActionsForControlEvents:UIControlEventEditingDidEnd];
}

- (void)cancelTrackingWithEvent:(UIEvent *)event {
    [self endTrackingWithTouch:nil withEvent:event];
}
@end
