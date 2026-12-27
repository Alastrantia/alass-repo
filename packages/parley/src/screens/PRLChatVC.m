#import "PRLChatVC.h"
#import "PRLCore.h"
#import "PRLInputBar.h"
#import "PRLModel.h"
#import "PRLModelSheet.h"
#import "PRLPhotoVC.h"
#import "PRLRowGroup.h"
#import "PRLRowList.h"
#import "PRLSettings.h"
#import "PRLSettingsVC.h"
#import "PRLTextVC.h"
#import "PRLWork.h"
#import <QuartzCore/QuartzCore.h>

@interface PRLChatVC () <PRLInputBarDelegate, PRLRowListDelegate, UIScrollViewDelegate,
                         UINavigationControllerDelegate, UIImagePickerControllerDelegate>
@end

@implementation PRLChatVC {
    PRLRowList *_list;
    PRLInputBar *_inputBar;
    UILabel *_welcome;
    UIButton *_titleButton;
    NSMutableArray *_groups; // of PRLRowGroup, one for each message that is ready
    CGFloat _keyboardHeight;
    CADisplayLink *_mover; // moves the list while an answer arrives
    PRLRow *_topRow;       // the list does not move further than this row: the last question
}

- (id)initWithChat:(PRLChat *)chat {
    if ((self = [super init])) {
        _chat = chat;
        _groups = [NSMutableArray array];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem =
        PRLBarSign(@"sign-new", Tr(@"New Chat"), self, @selector(openNewChat));
    [self addTitleButton];
    _list = [[PRLRowList alloc] initWithFrame:self.view.bounds];
    _list.rowDelegate = self;
    _list.delegate = self;
    _list.contentInset = UIEdgeInsetsMake(6, 0, 0, 0); // the torn edge covers the first points
    [self.view addSubview:_list];
    [self addTornEdge];
    [self addWelcome];
    _inputBar = [[PRLInputBar alloc] initWithFrame:CGRectMake(0, self.pageHeight - 44, 320, 44)];
    _inputBar.delegate = self;
    [self.view addSubview:_inputBar];
    _inputBar.text = _chat.draft;
    [self addGestures];
    [self placeViews];
    [self makeGroups];

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(keyboardWillChange:)
                   name:UIKeyboardWillShowNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(keyboardWillChange:)
                   name:UIKeyboardWillHideNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(saveDraft)
                   name:UIApplicationDidEnterBackgroundNotification
                 object:nil];
    if ([PRLWork exchangeOf:_chat]) [self watch:[PRLWork exchangeOf:_chat]];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopMoving];
    [self saveDraft];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    _list.isPreparingRows = YES;
    [_list flashScrollIndicators];
}

- (void)saveDraft {
    NSString *draft = _inputBar.text;
    if ([draft isEqual:_chat.draft ?: @""]) return;
    _chat.draft = draft;
    if (_chat.messages.count) [_chat save];
}

- (void)focus {
    [_inputBar.field becomeFirstResponder];
}

// ---- views ----

- (void)addTitleButton {
    _titleButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _titleButton.frame = CGRectMake(0, 0, 160, PRLBarHeight);
    _titleButton.titleLabel.font = PRLBoldFont(17);
    _titleButton.titleLabel.shadowOffset = CGSizeMake(0, -1);
    [_titleButton setTitleColor:PRLCream forState:UIControlStateNormal];
    [_titleButton setTitleColor:RGBColor(0xe3bfa4) forState:UIControlStateHighlighted];
    [_titleButton setTitleShadowColor:PRLStitchShadow forState:UIControlStateNormal];
    [_titleButton addTarget:self
                     action:@selector(selectModel)
           forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.titleView = _titleButton;
    [self updateTitle];
}

- (void)updateTitle {
    NSString *name = [PRLModel modelWithIdentifier:_chat.model].name;
    [_titleButton setTitle:[name stringByAppendingString:@" ▾"] forState:UIControlStateNormal];
    _titleButton.accessibilityLabel = [NSString stringWithFormat:Tr(@"Model: %@"), name];
}

- (void)addWelcome {
    _welcome = PRLPaperLabel(CGRectMake(45, 0, 230, 60), PRLSerifFont(21), PRLFadedInk);
    _welcome.text = Tr(@"What do you want to talk about?");
    _welcome.numberOfLines = 2;
    _welcome.textAlignment = NSTextAlignmentCenter;
    [self.view insertSubview:_welcome belowSubview:_list];
}

- (void)addGestures {
    [_list addGestureRecognizer:[[UILongPressGestureRecognizer alloc]
                                    initWithTarget:self
                                            action:@selector(showMenu:)]];
    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(hideKeyboard)];
    tap.cancelsTouchesInView = NO;
    [_list addGestureRecognizer:tap];
}

- (void)hideKeyboard {
    [_inputBar.field resignFirstResponder];
}

- (void)placeViews {
    CGFloat height = _inputBar.neededHeight, bottom = self.pageHeight - _keyboardHeight;
    _inputBar.frame = CGRectMake(0, bottom - height, 320, height);
    CGFloat listHeight = bottom - height;
    // The text above the keyboard moves up with it.
    CGFloat hidden = _list.frame.size.height - listHeight;
    BOOL isAtEnd = _list.contentOffset.y >= _list.lowestOffset - 60;
    _list.frame = CGRectMake(0, 0, 320, listHeight);
    if (hidden && isAtEnd) _list.contentOffset = CGPointMake(0, MAX(-6, _list.lowestOffset ?: -6));
    _welcome.center = CGPointMake(160, roundf(listHeight * .45));
    _welcome.frame = CGRectIntegral(_welcome.frame);
}

- (void)keyboardWillChange:(NSNotification *)note {
    CGRect frame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    BOOL isHidden = [note.name isEqual:UIKeyboardWillHideNotification];
    _keyboardHeight = isHidden ? 0 : frame.size.height;
    [UIView
        animateWithDuration:[note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue]
                      delay:0
                    options:[note.userInfo[UIKeyboardAnimationCurveUserInfoKey] integerValue] << 16
                 animations:^{ [self placeViews]; }
                 completion:nil];
}

- (void)inputBarDidChangeHeight {
    [UIView animateWithDuration:.15
                     animations:^{
                         [self placeViews];
                         [_inputBar layoutIfNeeded];
                     }];
}

// ---- messages ----

- (PRLRowGroup *)groupOf:(PRLMessage *)message {
    PRLRowGroup *group = [[PRLRowGroup alloc] initWithMessage:message
                                                         chat:_chat
                                                     sizeStep:[PRLSettings textSize]];
    group.isLast = message == _chat.messages.lastObject;
    return group;
}

// Makes only the messages that are visible now, from the end. The older ones follow in the
// background, so a long chat opens as quickly as a short one.
- (void)makeGroups {
    NSMutableArray *older = [NSMutableArray array];
    CGFloat height = 0;
    for (PRLMessage *message in _chat.messages.reverseObjectEnumerator) {
        PRLRowGroup *group = [self groupOf:message];
        BOOL isVisible = height < _list.bounds.size.height;
        [isVisible ? _groups : older insertObject:group atIndex:0];
        if (!isVisible) continue;
        [group update];
        height += group.height;
    }
    [self showRows];
    _list.contentOffset = CGPointMake(0, _list.lowestOffset ?: -6);
    if (!older.count) return;
    PRLBackground(^{
        [older makeObjectsPerformSelector:@selector(update)];
        PRLMain(^{
            [_groups
                insertObjects:older
                    atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, older.count)]];
            [self showRows];
        });
    });
}

- (void)showRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (PRLRowGroup *group in _groups)
        [rows addObjectsFromArray:group.rows];
    _list.rows = rows;
    _welcome.hidden = _chat.messages.count > 0;
}

- (void)updateLastGroups {
    for (PRLRowGroup *group in _groups) {
        BOOL isLast = group.message == _chat.messages.lastObject;
        if (group.isLast == isLast) continue;
        group.isLast = isLast;
        [group update];
    }
}

// ---- send ----

- (void)inputBarSend {
    if (![PRLSettings key]) return [self openSettings];
    NSMutableArray *names = [NSMutableArray array];
    for (PRLPhoto *photo in _inputBar.photos)
        [names addObject:[_chat addPhoto:photo.jpeg small:photo.small]];
    PRLQuestion *question = [_chat addQuestion:PRLTrimmed(_inputBar.text) photos:names];
    _chat.draft = nil;
    [_inputBar clear];
    [self hideKeyboard]; // the screen is small, and the answer needs the space
    PRLRowGroup *group = [self groupOf:question];
    [group update];
    [_groups addObject:group];
    [self startAnswer];
}

- (void)startAnswer {
    PRLExchange *exchange = [PRLWork startAnswerFor:_chat];
    [_groups addObject:[self groupOf:exchange.answer]];
    [self updateLastGroups];
    [_groups.lastObject update];
    [self showRows];
    [self watch:exchange];
}

- (void)watch:(PRLExchange *)exchange {
    __weak PRLChatVC *weakSelf = self;
    _inputBar.isRunning = YES;
    exchange.onChange = ^{ [weakSelf answerDidChange]; };
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(workDidChange:)
                                                 name:PRLWorkDidChange
                                               object:_chat];
    [self startMoving];
}

- (void)answerDidChange {
    [_groups.lastObject update];
    [self showRows];
}

- (void)workDidChange:(NSNotification *)note {
    if ([PRLWork exchangeOf:_chat]) return;
    [[NSNotificationCenter defaultCenter] removeObserver:self name:PRLWorkDidChange object:_chat];
    _inputBar.isRunning = NO;
    [self answerDidChange];
}

- (void)inputBarStop {
    [[PRLWork exchangeOf:_chat] stop];
}

- (void)retry {
    if ([PRLWork exchangeOf:_chat] || ![_chat.messages.lastObject isKindOfClass:[PRLAnswer class]])
        return;
    [_chat.messages removeLastObject];
    [_groups removeLastObject];
    [self startAnswer];
}

- (void)editQuestion:(PRLRowGroup *)group {
    PRLQuestion *question = (PRLQuestion *)group.message;
    NSUInteger index = [_groups indexOfObjectIdenticalTo:group];
    NSUInteger messageIndex = [_chat.messages indexOfObjectIdenticalTo:question];
    if (index == NSNotFound || messageIndex == NSNotFound || [PRLWork exchangeOf:_chat]) return;
    [_chat.messages
        removeObjectsInRange:NSMakeRange(messageIndex, _chat.messages.count - messageIndex)];
    [_groups removeObjectsInRange:NSMakeRange(index, _groups.count - index)];
    [self updateLastGroups];
    [self showRows];
    [_inputBar clear];
    _inputBar.text = question.text;
    for (NSString *name in question.photos)
        [self addPhoto:[UIImage imageWithContentsOfFile:[_chat pathOfPhoto:name]]];
    [self focus];
}

// ---- move the list while an answer arrives ----

// The list follows the text, but only until the question is at the top of the screen. So the start
// of a long answer stays visible, and nobody must read as fast as Claude writes.
- (void)startMoving {
    [self stopMoving];
    for (PRLRowGroup *group in _groups)
        if ([group.message isKindOfClass:[PRLQuestion class]]) _topRow = group.rows.lastObject;
    // The link keeps its target alive, so it stops when the answer is complete.
    _mover = [CADisplayLink displayLinkWithTarget:self selector:@selector(move)];
    [_mover addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)stopMoving {
    [_mover invalidate];
    _mover = nil;
}

- (void)move {
    CGFloat target = MIN(_list.lowestOffset, [_list topOfRow:_topRow]);
    CGFloat now = _list.contentOffset.y, distance = target - now;
    if (distance < .5) {
        if (![PRLWork exchangeOf:_chat]) [self stopMoving];
        return;
    }
    // Quick at the start and slow at the end. Whole pixels keep the text sharp.
    CGFloat step = MAX(.5, distance * .16);
    _list.contentOffset = CGPointMake(0, roundf((now + step) * 2) / 2);
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    [self stopMoving];
}

// ---- touches in the list ----

- (PRLRowGroup *)groupOfRow:(PRLRow *)row {
    for (PRLRowGroup *group in _groups)
        if ([group.rows indexOfObjectIdenticalTo:row] != NSNotFound) return group;
    return nil;
}

- (void)didTouch:(PRLAction *)action inRow:(PRLRow *)row {
    PRLRowGroup *group = [self groupOfRow:row];
    switch (action.kind) {
    case PRLActionOpen:
        [[UIApplication sharedApplication] openURL:[NSURL URLWithString:action.value]];
        break;
    case PRLActionCopy:
        [self copyText:PRLPlainText(action.value)
                isCode:[row isKindOfClass:[PRLCodeRow class]] ? action.value : nil];
        break;
    case PRLActionShare:
        [self share:PRLPlainText(action.value)];
        break;
    case PRLActionPhoto:
        [self openPhoto:action.value];
        break;
    case PRLActionRetry:
        [self retry];
        break;
    case PRLActionSettings:
        [self openSettings];
        break;
    case PRLActionToggleSteps:
        group.showsSteps = !group.showsSteps;
        [group update];
        [self showRows];
        break;
    case PRLActionToggleSources:
        [self toggleSourcesOf:group];
        break;
    }
}

- (void)toggleSourcesOf:(PRLRowGroup *)group {
    group.showsSources = !group.showsSources;
    [group update];
    [self showRows];
    if (!group.showsSources) return;
    // Show the start of the list of sources.
    for (PRLRow *row in group.rows)
        if ([row isKindOfClass:[PRLFooterRow class]]) {
            CGFloat top = [_list topOfRow:row] - _list.bounds.size.height * .4;
            CGFloat target = MIN(_list.lowestOffset, MAX(_list.contentOffset.y, top));
            [_list setContentOffset:CGPointMake(0, target) animated:YES];
        }
}

- (void)copyText:(NSString *)text isCode:(NSString *)code {
    [UIPasteboard generalPasteboard].string = code ?: text;
    ShowNote(Tr(@"Copied"), self.view);
}

- (void)share:(NSString *)text {
    UIActivityViewController *sheet =
        [[UIActivityViewController alloc] initWithActivityItems:@[ text ]
                                          applicationActivities:nil];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)openPhoto:(NSString *)smallPath {
    // The large version has the same name without "small-".
    NSString *name = [smallPath.lastPathComponent stringByReplacingOccurrencesOfString:@"small-"
                                                                            withString:@""];
    PRLPhotoVC *screen = [[PRLPhotoVC alloc] initWithPath:[_chat pathOfPhoto:name]];
    [self presentViewController:screen animated:YES completion:nil];
}

- (void)showMenu:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan) return;
    PRLRowGroup *group = [self groupOfRow:[_list rowAt:[press locationInView:_list]]];
    if (group) [self showMenuOf:group];
}

- (void)showMenuOf:(PRLRowGroup *)group {
    BOOL isQuestion = [group.message isKindOfClass:[PRLQuestion class]],
         isRunning = [PRLWork exchangeOf:_chat] != nil;
    NSString *text = isQuestion ? [(PRLQuestion *)group.message text]
                                : PRLPlainText([(PRLAnswer *)group.message text]);
    NSMutableArray *titles = [NSMutableArray array], *actions = [NSMutableArray array];
    void (^add)(NSString *, dispatch_block_t) = ^(NSString *title, dispatch_block_t action) {
        [titles addObject:title];
        [actions addObject:[action copy]];
    };
    if (text.length) {
        add(Tr(@"Copy"), ^{ [self copyText:text isCode:nil]; });
        add(Tr(@"Select Text"), ^{ [self openText:text]; });
        add(Tr(@"Share"), ^{ [self share:text]; });
    }
    if (isQuestion && !isRunning) add(Tr(@"Edit and Send Again"), ^{ [self editQuestion:group]; });
    if (!isQuestion && !isRunning && group.isLast) add(Tr(@"Try Again"), ^{ [self retry]; });
    if (!titles.count) return;
    [self hideKeyboard];
    ShowChoices(nil, titles, nil, self.view,
                ^(NSInteger index) { ((dispatch_block_t)actions[index])(); });
}

- (void)openText:(NSString *)text {
    PRLTextVC *screen = [[PRLTextVC alloc] initWithTitle:Tr(@"Select Text") text:text done:nil];
    [self.navigationController pushViewController:screen animated:YES];
}

// ---- photos ----

- (void)inputBarAddPhoto {
    [self hideKeyboard];
    BOOL hasCamera =
        [UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera];
    if (!hasCamera) return [self openPicker:UIImagePickerControllerSourceTypePhotoLibrary];
    ShowChoices(nil, @[ Tr(@"Take Photo"), Tr(@"Choose Photo") ], nil, self.view,
                ^(NSInteger index) {
                    [self openPicker:index ? UIImagePickerControllerSourceTypePhotoLibrary
                                           : UIImagePickerControllerSourceTypeCamera];
                });
}

- (void)openPicker:(UIImagePickerControllerSourceType)source {
    UIImagePickerController *picker = [UIImagePickerController new];
    picker.sourceType = source;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker
    didFinishPickingMediaWithInfo:(NSDictionary *)info {
    [self addPhoto:info[UIImagePickerControllerOriginalImage]];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)addPhoto:(UIImage *)image {
    if (!image) return;
    [_inputBar expectPhoto];
    [PRLPhoto makeFrom:image done:^(PRLPhoto *photo) { [_inputBar addPhoto:photo]; }];
}

// ---- other screens ----

- (void)selectModel {
    [self hideKeyboard];
    [PRLModelSheet showIn:self.navigationController.view
                    model:_chat.model
                   effort:_chat.effort
                     cost:_chat.messages.count ? _chat.cost : -1
                     done:^(NSString *model, NSString *effort) {
                         _chat.model = model;
                         _chat.effort = effort;
                         [PRLSettings setModel:model
                                        effort:effort]; // new chats start with the same model
                         if (_chat.messages.count) [_chat save];
                         [self updateTitle];
                     }];
}

- (void)openSettings {
    [self.navigationController pushViewController:[PRLSettingsVC shared] animated:YES];
}

- (void)openNewChat {
    if (!_chat.messages.count) return [self focus];
    PRLChatVC *screen = [[PRLChatVC alloc] initWithChat:[[PRLStore shared] newChat]];
    NSArray *stack = @[ self.navigationController.viewControllers[0], screen ];
    [self.navigationController setViewControllers:stack animated:YES];
}

@end
