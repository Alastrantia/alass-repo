#import "PRLTextVC.h"
#import "PRLCore.h"

@implementation PRLTextVC {
    NSString *_text;
    UITextView *_field;
    UILabel *_hintLabel;
    void (^_done)(NSString *);
}

- (id)initWithTitle:(NSString *)title text:(NSString *)text done:(void (^)(NSString *text))done {
    if ((self = [super init])) {
        self.title = title;
        _text = text;
        _done = [done copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CGFloat top = 8;
    if (_hint) {
        _hintLabel = PRLPaperLabel(CGRectMake(18, 16, 284, 0), PRLFont(13), PRLFadedInk);
        _hintLabel.numberOfLines = 0;
        _hintLabel.text = _hint;
        CGFloat height = [_hintLabel sizeThatFits:CGSizeMake(284, 200)].height;
        _hintLabel.frame = CGRectMake(18, 16, 284, height);
        [self.view addSubview:_hintLabel];
        top = 16 + height + 2;
    }
    _field = [[UITextView alloc] initWithFrame:CGRectMake(10, top, 300, self.pageHeight - top)];
    _field.backgroundColor = [UIColor clearColor];
    _field.font = PRLSerifFont(17);
    _field.textColor = PRLInk;
    _field.text = _text;
    _field.editable = _done != nil;
    _field.accessibilityLabel = self.title;
    [self.view addSubview:_field];
    [self addTornEdge];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardWillShow:)
                                                 name:UIKeyboardWillShowNotification
                                               object:nil];
    if (_done) [_field becomeFirstResponder];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)keyboardWillShow:(NSNotification *)note {
    CGFloat keyboard = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue].size.height;
    CGRect frame = _field.frame;
    frame.size.height = self.pageHeight - keyboard - frame.origin.y;
    _field.frame = frame;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (_done) _done(PRLTrimmed(_field.text));
}

@end
