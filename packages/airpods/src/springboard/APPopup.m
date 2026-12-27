#import "APPopup.h"
#import "APPods.h"
#import "APModel.h"
#import "APResources.h"
#import "APStage.h"
#import <QuartzCore/QuartzCore.h>

@interface UIImage (Private)
+ (UIImage *)kitImageNamed:(NSString *)name; // the pictures of UIKit itself
@end

static const CGFloat PanelWidth = 320;
static const CGFloat PanelHeight = 330; // more than the visible height: hides the gap at the bottom
static const CGFloat VisibleHeight = 236, VisibleHeightWithModes = 306;
static const CGFloat StageTop = 47;
static const CGFloat ShadowHeight = 8;
static const NSTimeInterval TimeOnScreen = 9;

@interface APPopupController : UIViewController
- (void)showPods:(APPods *)pods animated:(BOOL)animated;
- (void)slideIn;
- (void)slideOut;
@end

static UIWindow *window;
static APPopupController *controller;

@implementation APPopup

+ (BOOL)isVisible {
    return window != nil;
}

+ (void)showPods:(APPods *)pods {
    if (window) {
        [controller showPods:pods animated:NO];
        return;
    }
    controller = [APPopupController new];
    window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    window.windowLevel = UIWindowLevelAlert + 5; // above the lock screen and the app switcher
    window.rootViewController = controller;
    window.hidden = NO;
    [controller showPods:pods animated:YES];
    [controller slideIn];
}

+ (void)updateWithPods:(APPods *)pods {
    [controller showPods:pods animated:NO];
}

+ (void)dismiss {
    [controller slideOut];
}

@end

@implementation APPopupController {
    UIView *_shade; // makes the screen behind the sheet darker
    UIView *_panel;
    APStage *_stage;
    UILabel *_name, *_modeName;
    UISegmentedControl *_modeControl;
    NSArray *_modes;
    UIButton *_doneButton;
    BOOL _isLeaving;
}

// ---- views ----

- (void)loadView {
    self.view = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    _shade = [[UIView alloc] initWithFrame:self.view.bounds];
    _shade.backgroundColor = [UIColor colorWithWhite:0 alpha:.45];
    _shade.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [_shade
        addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                     action:@selector(slideOut)]];
    [self.view addSubview:_shade];
    [self addPanel];

    _name = APMakeLabel([UIFont boldSystemFontOfSize:19], [UIColor whiteColor],
                        [UIColor blackColor], -1);
    _name.frame = CGRectMake(16, 11, PanelWidth - 32, 26);
    _name.adjustsFontSizeToFitWidth = YES;
    _name.minimumScaleFactor = .7;
    [_panel addSubview:_name];

    _stage = [[APStage alloc] initWithFrame:CGRectMake(0, StageTop, PanelWidth, [APStage height])];
    [_panel addSubview:_stage];

    UIColor *silver = [UIColor colorWithWhite:.78 alpha:1];
    _modeName = APMakeLabel([UIFont systemFontOfSize:13], silver, [UIColor blackColor], -1);
    [_panel addSubview:_modeName];
    [self addDoneButton];
}

// The graphics chip of the iPhone 4 can draw only about two transparent layers in full screen size
// at 60 frames each second. The shade is one. Thus the panel must be opaque: draw its background
// into one narrow picture, and let iOS make it wide.
static UIImage *PanelBackground(void) {
    UIImage *gloss = [UIImage kitImageNamed:@"UIAlertSheetBlackBackground.png"];
    gloss = [gloss resizableImageWithCapInsets:UIEdgeInsetsMake(42, 0, 1, 0)];
    CGRect bounds = CGRectMake(0, 0, 4, PanelHeight);
    BOOL isOpaque = YES;
    UIGraphicsBeginImageContextWithOptions(bounds.size, isOpaque, 0);
    [[UIColor colorWithWhite:.04 alpha:1] setFill];
    UIRectFill(bounds);
    [gloss drawInRect:bounds];
    UIImage *background = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return background;
}

// A layer shadow is slow too. This picture of a shadow is only a few points high.
static UIImage *PanelShadow(void) {
    CGSize size = CGSizeMake(1, ShadowHeight);
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    for (CGFloat y = 0; y < ShadowHeight; y += .5) {
        CGFloat strength = (y + .5) / ShadowHeight;
        [[UIColor colorWithWhite:0 alpha:.45 * strength * strength] setFill];
        UIRectFill(CGRectMake(0, y, 1, .5));
    }
    UIImage *shadow = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return shadow;
}

- (void)addPanel {
    _panel = [[UIView alloc] initWithFrame:CGRectMake(0, 0, PanelWidth, PanelHeight)];
    UIImageView *background = [[UIImageView alloc] initWithImage:PanelBackground()];
    background.frame = _panel.bounds;
    UIImageView *shadow = [[UIImageView alloc] initWithImage:PanelShadow()];
    shadow.frame = CGRectMake(0, -ShadowHeight, PanelWidth, ShadowHeight);
    [_panel addSubview:background];
    [_panel addSubview:shadow];
    [_panel addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                         action:@selector(drag:)]];
    [self.view addSubview:_panel];
}

- (void)addDoneButton {
    UIImage *normal = [UIImage kitImageNamed:@"UIAlertSheetBlackCancelButton.png"];
    UIImage *pressed = [UIImage kitImageNamed:@"UIAlertSheetDefaultButtonPressed.png"];
    _doneButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [_doneButton setBackgroundImage:[normal stretchableImageWithLeftCapWidth:13 topCapHeight:0]
                           forState:UIControlStateNormal];
    [_doneButton setBackgroundImage:[pressed stretchableImageWithLeftCapWidth:13 topCapHeight:0]
                           forState:UIControlStateHighlighted];
    [_doneButton setTitle:APText(@"Done") forState:UIControlStateNormal];
    [_doneButton setTitleShadowColor:[UIColor colorWithWhite:0 alpha:.7]
                            forState:UIControlStateNormal];
    _doneButton.titleLabel.font = [UIFont boldSystemFontOfSize:20];
    _doneButton.titleLabel.shadowOffset = CGSizeMake(0, -1);
    [_doneButton addTarget:self
                    action:@selector(slideOut)
          forControlEvents:UIControlEventTouchUpInside];
    [_panel addSubview:_doneButton];
}

- (CGFloat)visibleHeight {
    return _modeControl ? VisibleHeightWithModes : VisibleHeight;
}

- (CGRect)panelFrame {
    CGSize screen = self.view.bounds.size;
    return CGRectMake((screen.width - PanelWidth) / 2, screen.height - self.visibleHeight,
                      PanelWidth, PanelHeight);
}

- (CGRect)hiddenPanelFrame {
    return CGRectOffset(self.panelFrame, 0, self.visibleHeight + ShadowHeight);
}

// ---- contents ----

- (void)showPods:(APPods *)pods animated:(BOOL)animated {
    [self view]; // makes the views if this is the first call
    _name.text = pods.name.length ? pods.name : [APModel modelWithProduct:pods.product].name;
    [_stage showPods:pods animated:animated];
    if (![pods.modes isEqual:_modes]) [self makeControlForModes:pods.modes];
    [self selectMode:pods.mode];

    CGFloat top = StageTop + [APStage height] + 6;
    _modeControl.frame = CGRectMake(24, top, 272, 40);
    _modeName.frame = CGRectMake(20, top + 43, 280, 18);
    _doneButton.frame = CGRectMake(20, self.visibleHeight - 60, 280, 46);
}

- (void)makeControlForModes:(NSArray *)modes {
    _modes = modes;
    [_modeControl removeFromSuperview];
    _modeControl = nil;
    if (modes.count < 2) return; // these AirPods have no noise control
    NSMutableArray *pictures = [NSMutableArray array];
    for (NSNumber *mode in modes)
        [pictures addObject:APImage([@"seg-" stringByAppendingString:APModeKey(mode.intValue)])];
    _modeControl = [[UISegmentedControl alloc] initWithItems:pictures];
    _modeControl.segmentedControlStyle = UISegmentedControlStyleBar;
    _modeControl.tintColor = [UIColor colorWithWhite:.12 alpha:1];
    [_modeControl addTarget:self
                     action:@selector(didSelectMode)
           forControlEvents:UIControlEventValueChanged];
    [_panel addSubview:_modeControl];
}

- (void)selectMode:(APMode)selectedMode {
    _modeName.text = _modeControl ? APModeName(selectedMode) : nil;
    if (!_modeControl) return;
    [_modes enumerateObjectsUsingBlock:^(NSNumber *mode, NSUInteger index, BOOL *stop) {
        BOOL isSelected = mode.intValue == selectedMode;
        NSString *picture = [NSString
            stringWithFormat:@"seg-%@%@", APModeKey(mode.intValue), isSelected ? @"-on" : @""];
        [_modeControl setImage:APImage(picture) forSegmentAtIndex:index];
        if (isSelected) _modeControl.selectedSegmentIndex = index;
    }];
}

- (void)didSelectMode {
    [[APPods shared] setSetting:APSettingMode
                             to:[_modes[_modeControl.selectedSegmentIndex] intValue]];
    [self dismissLater];
}

// ---- movement ----

- (void)dismissLater {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(slideOut) object:nil];
    [self performSelector:@selector(slideOut) withObject:nil afterDelay:TimeOnScreen];
}

- (void)slideIn {
    _panel.frame = self.hiddenPanelFrame;
    _shade.alpha = 0;
    [UIView animateWithDuration:.38
                          delay:0
                        options:UIViewAnimationOptionCurveEaseOut |
                                UIViewAnimationOptionAllowUserInteraction
                     animations:^{
                         _shade.alpha = 1;
                         _panel.frame = self.panelFrame;
                     }
                     completion:nil];
    [self dismissLater];
}

- (void)slideOut {
    if (_isLeaving) return;
    _isLeaving = YES;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(slideOut) object:nil];
    [UIView animateWithDuration:.3
        delay:0
        options:UIViewAnimationOptionCurveEaseIn
        animations:^{
            _shade.alpha = 0;
            _panel.frame = self.hiddenPanelFrame;
        }
        completion:^(BOOL finished) {
            window.hidden = YES;
            window.rootViewController = nil;
            window = nil;
            controller = nil;
        }];
}

// The sheet follows the finger down. It leaves if the user pulls it far enough, or quickly.
- (void)drag:(UIPanGestureRecognizer *)gesture {
    if (_isLeaving) return;
    CGFloat distance = MAX(0, [gesture translationInView:_panel].y);
    CGFloat speed = [gesture velocityInView:_panel].y;
    if (gesture.state == UIGestureRecognizerStateChanged) {
        _panel.frame = CGRectOffset(self.panelFrame, 0, distance);
        _shade.alpha = 1 - distance / self.visibleHeight;
        [self dismissLater];
    } else if (gesture.state == UIGestureRecognizerStateEnded ||
               gesture.state == UIGestureRecognizerStateCancelled) {
        if (distance > self.visibleHeight / 3 || speed > 600) {
            [self slideOut];
            return;
        }
        [UIView animateWithDuration:.2
                         animations:^{
                             _panel.frame = self.panelFrame;
                             _shade.alpha = 1;
                         }];
    }
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)orientation {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskAll;
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    BOOL isMoving = _panel.layer.animationKeys.count > 0 || _shade.alpha < 1;
    if (!isMoving && !_isLeaving) _panel.frame = self.panelFrame; // after a rotation
}

@end
