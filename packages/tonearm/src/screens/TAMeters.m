// The third page of the player: two VU meters, left and right.
#import "TAMeters.h"

// The needle is a damped spring with the values of a real VU meter: it needs 300 ms to rise and
// goes 1 % too far.
static const double kNeedleFrequency = 13.5; // radians per second
static const double kNeedleDamping = 0.81;
// 0 VU is an RMS level of -15 dBFS. The scale is linear in voltage.
static const double kScaleLow = 0.1, kScaleHigh = 1.4125;

@implementation TAMeters {
    CALayer *_needles[2];
    double _position[2], _velocity[2]; // 0 = left end of the scale, 1 = right end
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.clipsToBounds = YES;
        UIImageView *background = [[UIImageView alloc] initWithImage:Picture(@"gunmetal")];
        [self addSubview:background];
        const CGFloat width = 300, height = 142, dots = 22; // dots: space for the page dots
        CGFloat gap = MAX(5, (frame.size.height - dots - 2 * height) / 3);
        CGFloat top = (frame.size.height - dots - 2 * height - gap) / 2 + 2;
        for (int i = 0; i < 2; i++) {
            UIImageView *meter = [[UIImageView alloc] initWithImage:Picture(@"vu")];
            meter.frame = CGRectMake(10, roundf(top + i * (height + gap)), width, height);
            [self addSubview:meter];
            // The pivot of the needle is below the window of the meter.
            UIView *window = [[UIView alloc] initWithFrame:CGRectMake(8, 8, 284, 126)];
            window.clipsToBounds = YES;
            [meter addSubview:window];
            CALayer *needle = [CALayer layer];
            needle.contents = (__bridge id)Picture(@"needle").CGImage;
            needle.bounds = CGRectMake(0, 0, 5, 140);
            needle.anchorPoint = CGPointMake(0.5, 1);
            needle.position = CGPointMake(142, 158);
            needle.edgeAntialiasingMask = 15; // all four edges
            [window.layer addSublayer:needle];
            _needles[i] = needle;
            UIImageView *glass = [[UIImageView alloc] initWithImage:Picture(@"vu-glass")];
            [meter addSubview:glass];
            needle.transform = CATransform3DMakeRotation(-0.78, 0, 0, 1);
        }
    }
    return self;
}

- (void)tick:(double)seconds left:(float)left right:(float)right {
    float levels[2] = {left, right};
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (int i = 0; i < 2; i++) {
        double target = MIN(1.06, MAX(0, (levels[i] * 5.6 - kScaleLow) / (kScaleHigh - kScaleLow)));
        // Small time steps keep the spring stable after a slow frame.
        int steps = MAX(1, (int)(seconds * 240));
        double step = seconds / steps;
        for (int k = 0; k < steps; k++) {
            _velocity[i] += (kNeedleFrequency * kNeedleFrequency * (target - _position[i]) -
                             2 * kNeedleDamping * kNeedleFrequency * _velocity[i]) *
                            step;
            _position[i] += _velocity[i] * step;
        }
        if (_position[i] < -0.02) { // the stop pin
            _position[i] = -0.02;
            _velocity[i] = 0;
        }
        // The scale goes from -43 to +43 degrees.
        _needles[i].transform =
            CATransform3DMakeRotation((-43 + 86 * _position[i]) * M_PI / 180, 0, 0, 1);
    }
    [CATransaction commit];
}
@end
