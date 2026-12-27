// A title line. A title that does not fit moves through, as in the Apple player.
#import "TAMarquee.h"

static const CGFloat kGap = 40; // between the end of the title and its next copy
static const double kPointsPerSecond = 30;
static const double kPause = 2.5; // seconds at the start of each pass

@implementation TAMarquee {
    UILabel *_first, *_second; // two copies, so that the title has no end
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.clipsToBounds = YES;
        _first = MakeLabel(self.bounds, TABold(16), [UIColor whiteColor], [UIColor blackColor], -1);
        _second =
            MakeLabel(self.bounds, TABold(16), [UIColor whiteColor], [UIColor blackColor], -1);
        [self addSubview:_first];
        [self addSubview:_second];
    }
    return self;
}

- (void)setText:(NSString *)text {
    if ([text isEqualToString:_text]) return;
    _text = [text copy];
    _first.text = _second.text = text;
    [self restartAnimation];
}

// iOS removes the animation when the view leaves the window.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self restartAnimation];
}

- (void)restartAnimation {
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;
    CGFloat textWidth = MIN(900, ceilf([_first sizeThatFits:CGSizeMake(2000, height)].width));
    [_first.layer removeAllAnimations];
    [_second.layer removeAllAnimations];
    _second.hidden = textWidth <= width;
    _first.textAlignment = textWidth <= width ? NSTextAlignmentCenter : NSTextAlignmentLeft;
    if (textWidth <= width) {
        _first.frame = self.bounds;
        return;
    }
    _first.frame = CGRectMake(0, 0, textWidth, height);
    _second.frame = CGRectMake(textWidth + kGap, 0, textWidth, height);
    if (!self.window) return;
    double moveTime = (textWidth + kGap) / kPointsPerSecond;
    CAKeyframeAnimation *animation =
        [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    animation.values = @[ @0, @0, @(-textWidth - kGap) ];
    animation.keyTimes = @[ @0, @(kPause / (kPause + moveTime)), @1 ];
    animation.duration = kPause + moveTime;
    animation.repeatCount = HUGE_VALF;
    animation.removedOnCompletion = NO;
    [_first.layer addAnimation:animation forKey:@"walk"];
    [_second.layer addAnimation:animation forKey:@"walk"];
}
@end
