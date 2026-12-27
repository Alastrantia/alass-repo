#import "PRLChatsVC.h"
#import "PRLChatCell.h"
#import "PRLChatVC.h"
#import "PRLCore.h"
#import "PRLSettingsVC.h"
#import "PRLWork.h"

@interface PRLChatsVC () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@end

@implementation PRLChatsVC {
    UITableView *_table;
    UITextField *_searchField;
    UILabel *_emptyLabel;
    NSArray *_chats;
    int _searchNumber; // an old search can end after a new one. Then its result is ignored.
}

- (id)init {
    if ((self = [super init])) self.title = Tr(@"Chats");
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.leftBarButtonItem =
        PRLBarSign(@"sign-settings", Tr(@"Settings"), self, @selector(openSettings));
    self.navigationItem.rightBarButtonItem =
        PRLBarSign(@"sign-new", Tr(@"New Chat"), self, @selector(openNewChat));
    _table = [[UITableView alloc] initWithFrame:self.view.bounds];
    _table.backgroundColor = [UIColor clearColor];
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.rowHeight = PRLChatCellHeight;
    _table.dataSource = self;
    _table.delegate = self;
    _table.tableHeaderView = [self searchHeader];
    [self.view addSubview:_table];
    [_table addGestureRecognizer:[[UILongPressGestureRecognizer alloc]
                                     initWithTarget:self
                                             action:@selector(showMenu:)]];
    _emptyLabel = PRLPaperLabel(CGRectMake(30, 150, 260, 60), PRLSerifFont(20), PRLFadedInk);
    _emptyLabel.numberOfLines = 2;
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_emptyLabel];
    [self addTornEdge];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    for (NSString *name in @[ PRLChatsDidChange, PRLWorkDidChange ])
        [center addObserver:self selector:@selector(reload) name:name object:nil];
    [center addObserver:self
               selector:@selector(keyboardDidChange:)
                   name:UIKeyboardDidShowNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(keyboardDidChange:)
                   name:UIKeyboardWillHideNotification
                 object:nil];
    [self reload];
    // The search field is above the first chat. Pull the list down to see it.
    _table.contentOffset =
        CGPointMake(0, _chats.count > 5 ? _table.tableHeaderView.bounds.size.height - 8 : 0);
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    NSIndexPath *selected = _table.indexPathForSelectedRow;
    if (selected) [_table deselectRowAtIndexPath:selected animated:animated];
}

- (void)keyboardDidChange:(NSNotification *)note {
    BOOL isHidden = [note.name isEqual:UIKeyboardWillHideNotification];
    CGFloat keyboard = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue].size.height;
    _table.contentInset = UIEdgeInsetsMake(0, 0, isHidden ? 0 : keyboard, 0);
}

// ---- search ----

- (UIView *)searchHeader {
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 52)];
    UIImageView *picture =
        [[UIImageView alloc] initWithImage:StretchedPicture(@"search-field", 14, 14, 15, 14)];
    picture.frame = CGRectMake(12, 15, 296, 31);
    [header addSubview:picture];
    UIImageView *glass = [[UIImageView alloc] initWithImage:Picture(@"sign-find")];
    glass.center = CGPointMake(28, 30);
    [header addSubview:glass];
    _searchField = [[UITextField alloc] initWithFrame:CGRectMake(42, 15, 258, 30)];
    _searchField.font = PRLFont(15);
    _searchField.textColor = PRLInk;
    _searchField.attributedPlaceholder = PRLPlaceholder(Tr(@"Search"), _searchField.font);
    _searchField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    _searchField.clearButtonMode = UITextFieldViewModeAlways;
    _searchField.returnKeyType = UIReturnKeySearch;
    _searchField.autocorrectionType = UITextAutocorrectionTypeNo;
    _searchField.delegate = self;
    [_searchField addTarget:self
                     action:@selector(reload)
           forControlEvents:UIControlEventEditingChanged];
    [header addSubview:_searchField];
    return header;
}

- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    [_searchField resignFirstResponder];
}

// ---- the list ----

- (void)reload {
    NSString *words = PRLTrimmed(_searchField.text ?: @"");
    int number = ++_searchNumber;
    if (!words.length) return [self showChats:[[PRLStore shared] chats]];
    PRLBackground(^{
        NSArray *found = [[PRLStore shared] chatsWithText:words];
        PRLMain(^{
            if (number == _searchNumber) [self showChats:found];
        });
    });
}

- (void)showChats:(NSArray *)chats {
    _chats = chats;
    _emptyLabel.hidden = chats.count > 0;
    _emptyLabel.text = _searchField.text.length ? Tr(@"No chat contains this text.")
                                                : Tr(@"There are no chats yet.");
    if (!_table.editing) [_table reloadData];
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _chats.count;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    PRLChatCell *cell = [table dequeueReusableCellWithIdentifier:@"chat"];
    if (!cell)
        cell = [[PRLChatCell alloc] initWithStyle:UITableViewCellStyleDefault
                                  reuseIdentifier:@"chat"];
    PRLChat *chat = _chats[path.row];
    [cell showChat:chat isWriting:[PRLWork exchangeOf:chat] != nil];
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [self open:_chats[path.row] animated:YES];
}

- (void)tableView:(UITableView *)table
    commitEditingStyle:(UITableViewCellEditingStyle)style
     forRowAtIndexPath:(NSIndexPath *)path {
    if (style != UITableViewCellEditingStyleDelete) return;
    PRLChat *chat = _chats[path.row];
    NSMutableArray *rest = [_chats mutableCopy];
    [rest removeObjectAtIndex:path.row];
    _chats = rest;
    [table deleteRowsAtIndexPaths:@[ path ] withRowAnimation:UITableViewRowAnimationAutomatic];
    [self remove:chat];
}

- (void)remove:(PRLChat *)chat {
    [[PRLWork exchangeOf:chat] stop];
    [[PRLStore shared] remove:chat];
}

- (void)showMenu:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *path = [_table indexPathForRowAtPoint:[press locationInView:_table]];
    if (path) [self showMenuOf:_chats[path.row]];
}

- (void)showMenuOf:(PRLChat *)chat {
    ShowChoices(chat.title, @[ Tr(@"Rename") ], Tr(@"Delete"), self.view, ^(NSInteger index) {
        if (index < 0) return [self remove:chat];
        AskForText(Tr(@"Rename"), nil, chat.title, Tr(@"Title"), Tr(@"OK"), ^(NSString *text) {
            chat.title = text;
            [chat save];
        });
    });
}

// ---- other screens ----

- (void)open:(PRLChat *)chat animated:(BOOL)animated {
    [_searchField resignFirstResponder];
    [self.navigationController pushViewController:[[PRLChatVC alloc] initWithChat:chat]
                                         animated:animated];
}

- (void)openNewChat {
    [self open:[[PRLStore shared] newChat] animated:YES];
}

- (void)openSettings {
    [self.navigationController pushViewController:[PRLSettingsVC shared] animated:YES];
}

@end
