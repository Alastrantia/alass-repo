// The metal keys of the bars and pages, and the icon buttons.
#import "TASkin.h"

static const CGFloat kKeyHeight = 31;
static const CGFloat kMinimumKeyWidth = 44;
static const CGFloat kMaximumKeyWidth = 130;
static const CGFloat kTouchSize = 46; // a touch area of at least this size

// Keys are drawn 31 pt high. A finger may land on the whole 44 pt of the bar around them.
@implementation TAKeyButton
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    CGSize size = self.bounds.size;
    CGRect touchArea = CGRectInset(self.bounds, MIN(-3, (size.width - kTouchSize) / 2),
                                   MIN(0, (size.height - kTouchSize) / 2));
    return CGRectContainsPoint(touchArea, point);
}
@end

static CGFloat TATitleWidth(NSString *title, UIFont *font) {
    UILabel *label = [UILabel new];
    label.font = font;
    label.text = title;
    return ceilf([label sizeThatFits:CGSizeMake(1000, 100)].width);
}

UIButton *TAKey(NSString *title, TAKeyStyle style, id target, SEL action) {
    UIButton *button = [TAKeyButton buttonWithType:UIButtonTypeCustom];
    NSString *picture = @[ @"btn", @"btn-done", @"back", @"btn-k", @"back-k" ][style];
    BOOL arrow = style == TAKeyBack || style == TAKeyDarkBack; // pointed on the left side
    BOOL done = style == TAKeyDone;
    BOOL light = style == TAKeyPlain || style == TAKeyBack || done; // light metal, dark text
    UIColor *ink = done ? RGBColor(0x4a2b00) : light ? TAInk : [UIColor whiteColor];

    // The pointed side needs a wider cap.
    CGFloat leftCap = arrow ? 14 : 7;
    CGFloat rightCap = 7;
    [button setBackgroundImage:StretchedPicture(picture, 8, leftCap, 8, rightCap)
                      forState:UIControlStateNormal];
    [button setBackgroundImage:StretchedPicture([picture stringByAppendingString:@"-down"], 8,
                                                leftCap, 8, rightCap)
                      forState:UIControlStateHighlighted];

    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = TABold(12);
    button.titleLabel.shadowOffset = CGSizeMake(0, light ? 1 : -1);
    [button setTitleColor:ink forState:UIControlStateNormal];
    [button setTitleShadowColor:done    ? [UIColor colorWithWhite:1 alpha:0.4]
                                : light ? TALift
                                        : [UIColor colorWithWhite:0 alpha:0.5]
                       forState:UIControlStateNormal];
    [button setTitleColor:[ink colorWithAlphaComponent:0.4] forState:UIControlStateDisabled];
    button.titleEdgeInsets = UIEdgeInsetsMake(-1, arrow ? 7 : 0, 0, 0);

    // The text width plus the margins at both sides.
    CGFloat width = TATitleWidth(title, button.titleLabel.font) + (arrow ? 28 : 22);
    button.frame =
        CGRectMake(0, 0, MIN(MAX(width, kMinimumKeyWidth), kMaximumKeyWidth), kKeyHeight);
    button.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    if (action)
        [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

UIBarButtonItem *TABarKey(NSString *title, TAKeyStyle style, id target, SEL action) {
    return [[UIBarButtonItem alloc] initWithCustomView:TAKey(title, style, target, action)];
}

UIButton *TAIcon(NSString *name, NSString *down, CGRect frame, id target, SEL action) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.frame = frame;
    [button setImage:Picture(name) forState:UIControlStateNormal];
    if (down)
        [button setImage:Picture(down) forState:UIControlStateHighlighted];
    else
        button.showsTouchWhenHighlighted = YES;
    if (action)
        [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}
