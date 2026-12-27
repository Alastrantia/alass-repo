#import "PRLSkin.h"
#import "PRLCore.h"
#import <QuartzCore/QuartzCore.h>

const CGFloat PRLBarHeight = 44;

UILabel *PRLPaperLabel(CGRect frame, UIFont *font, UIColor *color) {
    return MakeLabel(frame, font, color, [UIColor colorWithWhite:1 alpha:.8], 1);
}

NSAttributedString *PRLPlaceholder(NSString *text, UIFont *font) {
    NSDictionary *look =
        @{NSFontAttributeName : font, NSForegroundColorAttributeName : RGBColor(0x8a7868)};
    return [[NSAttributedString alloc] initWithString:text attributes:look];
}

// ---- buttons ----

// A finger is larger than a button in the bar. So the button also reacts around its picture.
@interface PRLButton : UIButton
@end

@implementation PRLButton
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    CGSize size = self.bounds.size;
    CGFloat x = MAX(0, 46 - size.width) / 2, y = MAX(0, 46 - size.height) / 2;
    return CGRectContainsPoint(CGRectInset(self.bounds, -x, -y), point);
}
@end

static const CGFloat ButtonHeight = 31; // the last point is the light lower edge

static PRLButton *LeatherButton(NSString *picture, CGFloat left, id target, SEL action) {
    PRLButton *button = [PRLButton buttonWithType:UIButtonTypeCustom];
    NSString *down = [picture stringByAppendingString:@"-down"];
    [button setBackgroundImage:StretchedPicture(picture, 10, left, 10, 7)
                      forState:UIControlStateNormal];
    [button setBackgroundImage:StretchedPicture(down, 10, left, 10, 7)
                      forState:UIControlStateHighlighted];
    button.adjustsImageWhenHighlighted = NO;
    [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

static void SetTitle(UIButton *button, NSString *title, CGFloat left, CGFloat right) {
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:PRLCream forState:UIControlStateNormal];
    [button setTitleShadowColor:PRLStitchShadow forState:UIControlStateNormal];
    button.titleLabel.font = PRLBoldFont(12);
    button.titleLabel.shadowOffset = CGSizeMake(0, -1);
    CGFloat width = ceilf([button.titleLabel sizeThatFits:CGSizeMake(200, 20)].width);
    button.frame = CGRectMake(0, 0, left + width + right, ButtonHeight);
    button.titleEdgeInsets = UIEdgeInsetsMake(0, left - right, 1, 0);
}

UIBarButtonItem *PRLBarButton(NSString *title, id target, SEL action) {
    PRLButton *button = LeatherButton(@"button", 7, target, action);
    SetTitle(button, title, 11, 11);
    return [[UIBarButtonItem alloc] initWithCustomView:button];
}

UIBarButtonItem *PRLBackButton(NSString *title, id target, SEL action) {
    PRLButton *button = LeatherButton(@"back", 17, target, action);
    SetTitle(button, title, 17, 9);
    return [[UIBarButtonItem alloc] initWithCustomView:button];
}

UIBarButtonItem *PRLBarSign(NSString *sign, NSString *label, id target, SEL action) {
    PRLButton *button = LeatherButton(@"button", 7, target, action);
    [button setImage:Picture(sign) forState:UIControlStateNormal];
    button.accessibilityLabel = label;
    button.frame = CGRectMake(0, 0, 38, ButtonHeight);
    button.imageEdgeInsets = UIEdgeInsetsMake(0, 0, 1, 0);
    return [[UIBarButtonItem alloc] initWithCustomView:button];
}

UIButton *PRLBigButton(NSString *title, BOOL isLight, id target, SEL action) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    NSString *picture = isLight ? @"big-light" : @"big";
    [button setBackgroundImage:StretchedPicture(picture, 21, 11, 22, 11)
                      forState:UIControlStateNormal];
    [button setBackgroundImage:StretchedPicture([picture stringByAppendingString:@"-down"], 21, 11,
                                                22, 11)
                      forState:UIControlStateHighlighted];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:isLight ? PRLRust : [UIColor whiteColor] forState:UIControlStateNormal];
    [button setTitleShadowColor:isLight ? [UIColor whiteColor] : PRLStitchShadow
                       forState:UIControlStateNormal];
    button.titleLabel.font = PRLBoldFont(17);
    button.titleLabel.shadowOffset = CGSizeMake(0, isLight ? 1 : -1);
    [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

void ShowNote(NSString *text, UIView *view) {
    UILabel *label = MakeLabel(CGRectZero, PRLBoldFont(15), PRLCream, nil, 0);
    label.text = text;
    label.textAlignment = NSTextAlignmentCenter;
    CGFloat width = ceilf([label sizeThatFits:CGSizeMake(260, 20)].width) + 32;
    label.frame =
        CGRectMake(roundf((320 - width) / 2), roundf(view.bounds.size.height * .4), width, 36);
    label.backgroundColor = [UIColor colorWithRed:.2 green:.13 blue:.09 alpha:.88];
    label.layer.cornerRadius = 8;
    label.clipsToBounds = YES;
    [view addSubview:label];
    [UIView animateWithDuration:.3
        delay:1
        options:0
        animations:^{ label.alpha = 0; }
        completion:^(BOOL finished) { [label removeFromSuperview]; }];
}

// ---- bars ----

@implementation PRLSkin

+ (void)apply {
    UINavigationBar *bars = [UINavigationBar appearance];
    [bars setBackgroundImage:Picture(@"bar") forBarMetrics:UIBarMetricsDefault];
    bars.shadowImage = [UIImage new]; // the torn edge has a shadow
#if !TARGET_OS_MACCATALYST
    // iOS 6 knows only the UITextAttribute keys.
    bars.titleTextAttributes = @{
        UITextAttributeFont : PRLBoldFont(20),
        UITextAttributeTextColor : PRLCream,
        UITextAttributeTextShadowColor : PRLStitchShadow,
        UITextAttributeTextShadowOffset : [NSValue valueWithUIOffset:UIOffsetMake(0, -1)]
    };
#else
    bars.titleTextAttributes =
        @{NSFontAttributeName : PRLBoldFont(20), NSForegroundColorAttributeName : PRLCream};
#endif
}

@end

// ---- screens ----

@implementation PRLViewController

- (id)init {
    if ((self = [super init]))
        self.navigationItem.hidesBackButton = YES; // the skin has its own one
    return self;
}

- (CGFloat)pageHeight {
    return AppHeight() - PRLBarHeight;
}

- (void)loadView {
    self.view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, self.pageHeight)];
    // The page has the height of an iPhone 5. The lower part is outside of an iPhone 4.
    UIImageView *page = [[UIImageView alloc] initWithImage:Picture(@"page")];
    self.view.clipsToBounds = YES;
    [self.view addSubview:page];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    // iOS 7 and later: keep the view below the bar, as on iOS 6. The old SDK does not know this
    // name.
    if ([self respondsToSelector:NSSelectorFromString(@"setEdgesForExtendedLayout:")])
        [self setValue:@0 forKey:@"edgesForExtendedLayout"];
    NSArray *stack = self.navigationController.viewControllers;
    if (stack.count > 1 && stack.lastObject == self) {
        NSString *title = [stack[stack.count - 2] title];
        self.navigationItem.leftBarButtonItem =
            PRLBackButton(title.length ? title : Tr(@"Back"), self, @selector(goBack));
    }
}

- (void)addTornEdge {
    [self.view addSubview:[[UIImageView alloc] initWithImage:Picture(@"torn")]];
}

- (void)goBack {
    [self.navigationController popViewControllerAnimated:YES];
}

@end

@implementation PRLNavigation

- (BOOL)shouldAutorotate {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}

@end
