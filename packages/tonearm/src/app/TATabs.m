// The library: four navigation controllers, and the tab bar that switches between them.
#import "TADeck.h"
#import "TAScreens.h"

enum { kTabCount = 4 };
static const CGFloat kTabBarHeight = 49;
static const CGFloat kTabWidth = 80;

static NSString *const kTabIcons[] = {@"search", @"songs", @"albums", @"mixtapes"};
static NSString *const kTabNames[] = {@"Search", @"Songs", @"Albums", @"Mixtapes"};

@implementation TATabs {
    UIView *_bar, *_holder; // the tab bar, and the space of the selected screen
    UIImageView *_selection, *_icons[kTabCount];
    UILabel *_names[kTabCount];
    NSInteger _current; // -1 before the first selection
    BOOL _prepared;
}

- (void)loadView {
    self.view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, AppHeight())];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    // iOS 7 and later put the view under the bars without this. iOS 6 does not have the property.
    if ([self respondsToSelector:NSSelectorFromString(@"setEdgesForExtendedLayout:")])
        [self setValue:@0 forKey:@"edgesForExtendedLayout"];
    CGSize size = self.view.bounds.size;
    self.view.backgroundColor = [UIColor blackColor];
    NSMutableArray *navigations = [NSMutableArray array];
    for (Class screen in
         @[ [TASearchVC class], [TASongsVC class], [TAShelfVC class], [TAMixtapesVC class] ])
        [navigations
            addObject:[[UINavigationController alloc] initWithRootViewController:[screen new]]];
    _navs = navigations;
    _holder =
        [[UIView alloc] initWithFrame:CGRectMake(0, 0, size.width, size.height - kTabBarHeight)];
    _holder.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _holder.clipsToBounds = YES;
    [self.view addSubview:_holder];
    [self buildBar:size];
    _current = -1;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(goToTab:)
                                                 name:@"TAGoTab"
                                               object:nil];
}

- (void)buildBar:(CGSize)size {
    _bar = [[UIView alloc]
        initWithFrame:CGRectMake(0, size.height - kTabBarHeight, size.width, kTabBarHeight)];
    _bar.autoresizingMask = UIViewAutoresizingFlexibleTopMargin;
    [_bar addSubview:[[UIImageView alloc] initWithImage:Picture(@"tabbar")]];
    [self.view addSubview:_bar];
    _selection = [[UIImageView alloc] initWithImage:Picture(@"tab-sel")];
    [_bar addSubview:_selection];
    for (int i = 0; i < kTabCount; i++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.frame = CGRectMake(i * kTabWidth, 0, kTabWidth, kTabBarHeight);
        button.tag = i;
        button.accessibilityLabel = Tr(kTabNames[i]);
        [button addTarget:self
                      action:@selector(tabTouched:)
            forControlEvents:UIControlEventTouchDown];
        [_bar addSubview:button];
        _icons[i] = [[UIImageView alloc]
            initWithImage:Picture([@"tab-" stringByAppendingString:kTabIcons[i]])];
        _icons[i].center = CGPointMake(i * kTabWidth + 40, 19);
        [_bar addSubview:_icons[i]];
        _names[i] =
            MakeLabel(CGRectMake(i * kTabWidth, 34, kTabWidth, 13), TABold(10), TAInk, TALift, 1);
        _names[i].textAlignment = NSTextAlignmentCenter;
        _names[i].text = Tr(kTabNames[i]);
        [_bar addSubview:_names[i]];
        if (i) {
            UIImageView *divider = [[UIImageView alloc] initWithImage:Picture(@"tab-div")];
            divider.frame = CGRectMake(i * kTabWidth - 1, 0, 2, kTabBarHeight);
            [_bar addSubview:divider];
        }
    }
}

#pragma mark - the screens

// All screens stay in the view, and only one is visible. To remove a screen and add it again is
// slow on an iPhone 4, because iOS then sends all its pictures to the graphics chip again.
- (BOOL)shouldAutomaticallyForwardAppearanceMethods {
    return NO; // else each hidden screen also gets viewWillAppear
}

- (void)addScreen:(NSInteger)i {
    UIViewController *navigation = _navs[i];
    if (navigation.parentViewController) return;
    [self addChildViewController:navigation];
    navigation.view.frame = _holder.bounds;
    navigation.view.hidden = YES;
    [_holder addSubview:navigation.view];
    [navigation didMoveToParentViewController:self];
}

// An iPhone 4 needs up to 0.5 s to make a screen. The app does this before you open it: first the
// pictures in the background, then one screen after the other while you do nothing. (A delayed
// call waits while you scroll.)
- (void)prepareAll {
    if (_prepared) return;
    _prepared = YES;
    TABackground(^{
        [TASkin preparePictures];
        [TADeck preparePictures];
        TAMain(^{ [self prepareNextScreen]; });
    });
}

- (void)prepareNextScreen {
    const NSTimeInterval pause = .3;
    for (NSInteger i = 0; i < kTabCount; i++) {
        if ([_navs[i] parentViewController]) continue;
        [self addScreen:i];
        [self performSelector:_cmd withObject:nil afterDelay:pause];
        return;
    }
    [[TANowVC shared] view];
    [[TAPlayer shared].engine prepareOutput];
}

- (UIViewController *)currentScreen {
    return _current >= 0 ? _navs[_current] : nil;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.currentScreen beginAppearanceTransition:YES animated:animated];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.currentScreen endAppearanceTransition];
    [self performSelector:@selector(prepareAll) withObject:nil afterDelay:.5];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.currentScreen beginAppearanceTransition:NO animated:animated];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [self.currentScreen endAppearanceTransition];
}

- (void)goToTab:(NSNotification *)note {
    [self select:[note.object intValue]];
}

// A touch on the selected tab goes back to its first screen.
- (void)tabTouched:(UIButton *)button {
    if (button.tag == _current)
        [_navs[_current] popToRootViewControllerAnimated:YES];
    else
        [self select:button.tag];
}

- (void)select:(NSInteger)i {
    [self view]; // makes _navs, if this is the first call
    if (i == _current || i < 0 || i >= kTabCount) return;
    UIViewController *old = self.currentScreen;
    [self addScreen:i];
    _current = i;
    UIViewController *new = self.currentScreen;
    [old beginAppearanceTransition:NO animated:NO];
    [new beginAppearanceTransition:YES animated:NO];
    old.view.hidden = YES;
    new.view.hidden = NO;
    [old endAppearanceTransition];
    [new endAppearanceTransition];
    _selection.center = CGPointMake(i * kTabWidth + 40, 24.5);
    for (int k = 0; k < kTabCount; k++) {
        _icons[k].image =
            Picture(([NSString stringWithFormat:@"tab-%@%@", kTabIcons[k], k == i ? @"-on" : @""]));
        _names[k].textColor = k == i ? RGBColor(0x232427) : TAInk;
        _names[k].shadowColor = [UIColor colorWithWhite:1 alpha:k == i ? 0.4 : 1];
    }
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}
@end
