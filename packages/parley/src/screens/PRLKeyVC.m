#import "PRLKeyVC.h"
#import "PRLChatVC.h"
#import "PRLComputerVC.h"
#import "PRLCore.h"
#import "PRLExchange.h"
#import "PRLSettings.h"

@interface PRLKeyVC () <UITextFieldDelegate>
@end

@implementation PRLKeyVC {
    UIScrollView *_scroll;
    UITextField *_field;
    UIButton *_button;
    UIActivityIndicatorView *_spinner;
    CGFloat _y; // the next view goes here
}

- (id)init {
    if ((self = [super init])) self.title = Tr(@"API Key");
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    _scroll.alwaysBounceVertical = YES;
    [self.view addSubview:_scroll];
    [self addTornEdge];
    _y = 22;
    [self addText:Tr(@"Connect to Claude") font:PRLSerifBoldFont(21) color:PRLInk gap:8];
    [self addText:Tr(@"Parley talks to the Claude API with your own key. The Max, Ultra and Team "
                     @"plans include API credits each month.")
             font:PRLFont(15)
            color:PRLInk
              gap:14];
    [self addStep:1 text:Tr(@"Get the credits of your plan: claude.ai, Settings, Billing.")];
    [self addStep:2 text:Tr(@"Make a key: platform.claude.com, API Keys.")];
    _y += 5;
    [self addField];
    _button = [self addButton:Tr(@"Connect") isLight:NO action:@selector(connect)];
    [self addButton:Tr(@"Type the Key on a Computer") isLight:YES action:@selector(openComputer)];
    if ([PRLSettings key])
        [self addButton:Tr(@"Remove the Key") isLight:YES action:@selector(removeKey)];
    _scroll.contentSize = CGSizeMake(320, _y + 10);
    [_scroll addGestureRecognizer:[[UITapGestureRecognizer alloc]
                                      initWithTarget:_field
                                              action:@selector(resignFirstResponder)]];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(keyboardWillChange:)
                   name:UIKeyboardWillShowNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(keyboardWillChange:)
                   name:UIKeyboardWillHideNotification
                 object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

// ---- views ----

- (void)addText:(NSString *)text font:(UIFont *)font color:(UIColor *)color gap:(CGFloat)gap {
    [self addText:text x:20 font:font color:color gap:gap];
}

- (void)addText:(NSString *)text
              x:(CGFloat)x
           font:(UIFont *)font
          color:(UIColor *)color
            gap:(CGFloat)gap {
    UILabel *label = PRLPaperLabel(CGRectMake(x, _y, 300 - x, 0), font, color);
    label.numberOfLines = 0;
    label.text = text;
    CGFloat height = ceilf([label sizeThatFits:CGSizeMake(300 - x, 200)].height);
    label.frame = CGRectMake(x, _y, 300 - x, height);
    [_scroll addSubview:label];
    _y += height + gap;
}

- (void)addStep:(int)number text:(NSString *)text {
    UILabel *label = PRLPaperLabel(CGRectMake(20, _y, 20, 20), PRLSerifBoldFont(17), PRLRust);
    label.text = [NSString stringWithFormat:@"%d", number];
    [_scroll addSubview:label];
    [self addText:text x:42 font:PRLFont(15) color:PRLInk gap:9];
}

- (void)addField {
    UIImageView *picture =
        [[UIImageView alloc] initWithImage:StretchedPicture(@"field", 14, 14, 15, 14)];
    picture.frame = CGRectMake(20, _y, 280, 40);
    [_scroll addSubview:picture];
    _field = [[UITextField alloc] initWithFrame:CGRectMake(32, _y, 260, 39)];
    _field.font = [UIFont fontWithName:@"Courier" size:15];
    _field.textColor = PRLInk;
    _field.attributedPlaceholder = PRLPlaceholder(@"sk-ant-…", _field.font);
    _field.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    _field.clearButtonMode = UITextFieldViewModeWhileEditing;
    _field.autocorrectionType = UITextAutocorrectionTypeNo;
    _field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _field.keyboardType = UIKeyboardTypeASCIICapable;
    _field.returnKeyType = UIReturnKeyGo;
    _field.accessibilityLabel = Tr(@"API Key");
    _field.delegate = self;
    [_scroll addSubview:_field];
    _y += 40 + 12;
}

- (UIButton *)addButton:(NSString *)title isLight:(BOOL)isLight action:(SEL)action {
    UIButton *button = PRLBigButton(title, isLight, self, action);
    button.frame = CGRectMake(20, _y, 280, 44);
    [_scroll addSubview:button];
    _y += 44 + 8;
    return button;
}

- (void)keyboardWillChange:(NSNotification *)note {
    BOOL isHidden = [note.name isEqual:UIKeyboardWillHideNotification];
    CGFloat keyboard =
        isHidden ? 0 : [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue].size.height;
    _scroll.contentInset = UIEdgeInsetsMake(0, 0, keyboard, 0);
    CGRect needed = CGRectUnion(_field.frame, _button.frame);
    if (!isHidden) [_scroll scrollRectToVisible:CGRectInset(needed, 0, -12) animated:YES];
}

// ---- connect ----

- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [self connect];
    return YES;
}

- (void)connect {
    NSString *key = PRLTrimmed(_field.text);
    [_field resignFirstResponder];
    if (key.length) [self check:key];
}

- (void)check:(NSString *)key {
    [self showWaiting:YES];
    PRLCheckKey(key, ^(NSString *error) {
        [self showWaiting:NO];
        if (error) return ShowAlert(Tr(@"This key does not work"), error);
        if (![PRLSettings setKey:key]) return ShowAlert(Tr(@"iOS cannot save the key"), nil);
        [self continueWithKey];
    });
}

- (void)showWaiting:(BOOL)isWaiting {
    _button.enabled = !isWaiting;
    [_button setTitle:isWaiting ? @"" : Tr(@"Connect") forState:UIControlStateNormal];
    if (!_spinner) {
        _spinner = [[UIActivityIndicatorView alloc]
            initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
        _spinner.center = CGPointMake(140, 21);
        [_button addSubview:_spinner];
    }
    if (isWaiting)
        [_spinner startAnimating];
    else
        [_spinner stopAnimating];
}

// The first key opens a new chat. A different key goes back to the settings.
- (void)continueWithKey {
    UINavigationController *navigation = self.navigationController;
    if (navigation.viewControllers.count > 2)
        return (void)[navigation popToViewController:navigation.viewControllers[1] animated:YES];
    PRLChatVC *chat = [[PRLChatVC alloc] initWithChat:[[PRLStore shared] newChat]];
    [navigation setViewControllers:@[ navigation.viewControllers[0], chat ] animated:YES];
}

- (void)removeKey {
    AskForOK(Tr(@"Remove the key from this iPhone?"), nil, Tr(@"Remove"), ^{
        [PRLSettings setKey:nil];
        [self goBack];
    });
}

- (void)openComputer {
    [_field resignFirstResponder];
    PRLComputerVC *screen = [PRLComputerVC new];
    screen.onKey = ^(NSString *key) {
        [self.navigationController popToViewController:self animated:YES];
        _field.text = key;
        [self performSelector:@selector(connect)
                   withObject:nil
                   afterDelay:.5]; // after the animation
    };
    [self.navigationController pushViewController:screen animated:YES];
}

@end
