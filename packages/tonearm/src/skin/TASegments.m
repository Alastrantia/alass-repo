// The segmented control. Each segment is a button; the selected one looks pressed in.
#import "TASkin.h"

static const CGFloat kHeight = 30;

@implementation TASegments {
    NSMutableArray *_buttons;
}

- (instancetype)initWithItems:(NSArray *)titles width:(CGFloat)width {
    if ((self = [super initWithFrame:CGRectMake(0, 0, width, kHeight)])) {
        UIImageView *background =
            [[UIImageView alloc] initWithImage:StretchedPicture(@"seg", 8, 7, 8, 7)];
        background.frame = self.bounds;
        [self addSubview:background];
        _buttons = [NSMutableArray array];
        CGFloat segmentWidth = width / titles.count;
        for (NSUInteger i = 0; i < titles.count; i++) {
            UIButton *button = [self buttonWithTitle:titles[i] index:i count:titles.count];
            button.frame = CGRectMake(roundf(i * segmentWidth), 0, roundf(segmentWidth), kHeight);
            [self addSubview:button];
            [_buttons addObject:button];
            if (i) {
                UIImageView *divider = [[UIImageView alloc]
                    initWithFrame:CGRectMake(roundf(i * segmentWidth) - 0.5, 0, 1, kHeight)];
                divider.image = Picture(@"seg-div");
                [self addSubview:divider];
            }
        }
        self.index = 0;
    }
    return self;
}

- (UIButton *)buttonWithTitle:(NSString *)title index:(NSUInteger)index count:(NSUInteger)count {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.tag = index;
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = TABold(13);
    button.titleLabel.shadowOffset = CGSizeMake(0, 1);
    button.titleEdgeInsets = UIEdgeInsetsMake(-1, 0, 0, 0);
    [button setTitleColor:TAInk forState:UIControlStateNormal];
    [button setTitleShadowColor:TALift forState:UIControlStateNormal];
    [button setTitleColor:RGBColor(0x232427) forState:UIControlStateSelected];
    [button setTitleShadowColor:[UIColor colorWithWhite:1 alpha:0.45]
                       forState:UIControlStateSelected];
    UIImage *pressed = [self pressedImageForSegment:index of:count];
    [button setBackgroundImage:pressed forState:UIControlStateSelected];
    [button setBackgroundImage:pressed forState:UIControlStateSelected | UIControlStateHighlighted];
    // Switch on touch down, so that the control reacts at once.
    [button addTarget:self
                  action:@selector(segmentTouched:)
        forControlEvents:UIControlEventTouchDown];
    return button;
}

// The touch area is larger than the drawn control.
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(CGRectInset(self.bounds, -4, -7), point);
}

// A touch in the extra margin goes to the nearest segment: move the point inside the bounds.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (![self pointInside:point withEvent:event]) return nil;
    CGPoint inside = CGPointMake(MAX(1, MIN(self.bounds.size.width - 1, point.x)),
                                 MAX(1, MIN(self.bounds.size.height - 1, point.y)));
    return [super hitTest:inside withEvent:event];
}

// Cut the part of "seg-on" for one segment, so that only the outer ends have round corners.
- (UIImage *)pressedImageForSegment:(NSUInteger)index of:(NSUInteger)count {
    UIImage *full = Picture(@"seg-on");
    CGFloat scale = full.scale;
    CGFloat width = full.size.width * scale;
    CGFloat height = full.size.height * scale;
    CGRect part = count == 1           ? CGRectMake(0, 0, width, height)
                  : index == 0         ? CGRectMake(0, 0, width / 2 + 1, height)
                  : index == count - 1 ? CGRectMake(width / 2 - 1, 0, width / 2 + 1, height)
                                       : CGRectMake(width / 2 - 1, 0, 3, height);
    CGImageRef cropped = CGImageCreateWithImageInRect(full.CGImage, part);
    UIImage *piece = [UIImage imageWithCGImage:cropped
                                         scale:scale
                                   orientation:UIImageOrientationUp];
    CGImageRelease(cropped);
    CGFloat leftCap = index == 0 ? 7 : 0;
    CGFloat rightCap = index == count - 1 ? 7 : 0;
    return [piece resizableImageWithCapInsets:UIEdgeInsetsMake(8, leftCap, 8, rightCap)
                                 resizingMode:UIImageResizingModeStretch];
}

- (void)segmentTouched:(UIButton *)button {
    if (_index == button.tag) return;
    self.index = button.tag;
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (void)setIndex:(NSInteger)index {
    _index = index;
    for (UIButton *button in _buttons)
        button.selected = button.tag == index;
}
@end
