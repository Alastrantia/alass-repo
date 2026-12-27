// TAVC, the base screen: back key, "Now Playing" key, table, empty page and the song menu.
#import "TASkin.h"

static const CGFloat kNavigationBarHeight = 44;
static const CGFloat kTabBarHeight = 49;

@implementation TAVC {
    UIButton *_nowKey; // the dark "Now Playing" arrow at the top right
    BOOL _visible;
}

- (void)loadView {
    CGFloat height = AppHeight() - kNavigationBarHeight - kTabBarHeight;
    self.view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, height)];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    // iOS 7 and later: keep the view below the bars, as on iOS 6. The selector test and the KVC
    // call let the code build with the old SDK.
    if ([self respondsToSelector:NSSelectorFromString(@"setEdgesForExtendedLayout:")])
        [self setValue:@0 forKey:@"edgesForExtendedLayout"];
    self.view.backgroundColor = TASilver;
    NSArray *stack = self.navigationController.viewControllers;
    if (stack.count > 1 && stack.lastObject == self) {
        // The back key shows the title of the screen below, if it is short enough.
        NSString *title = [stack[stack.count - 2] title];
        if (!title.length || title.length > 11) title = Tr(@"Back");
        self.navigationItem.leftBarButtonItem = TABarKey(title, TAKeyBack, self, @selector(goBack));
    }
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(libraryChanged) name:TALibraryChanged object:nil];
    [center addObserver:self selector:@selector(onPlayer) name:TAPlayerChanged object:nil];
    [center addObserver:self selector:@selector(onDownload:) name:TADownloadsChanged object:nil];
    [self updateNowKey];
}

- (void)makeNowKey {
    _nowKey = [TAKeyButton buttonWithType:UIButtonTypeCustom];
    _nowKey.frame = CGRectMake(0, 0, 66, 31);
    [_nowKey setBackgroundImage:StretchedPicture(@"nowbtn", 8, 7, 8, 14)
                       forState:UIControlStateNormal];
    [_nowKey setBackgroundImage:StretchedPicture(@"nowbtn-down", 8, 7, 8, 14)
                       forState:UIControlStateHighlighted];
    UILabel *label = _nowKey.titleLabel;
    label.numberOfLines = 2;
    label.font = TABold(11);
    label.textAlignment = NSTextAlignmentCenter;
    label.shadowOffset = CGSizeMake(0, -1);
    label.lineBreakMode = NSLineBreakByWordWrapping;
    [_nowKey setTitle:Tr(@"Now\nPlaying") forState:UIControlStateNormal];
    [_nowKey setTitleShadowColor:[UIColor colorWithWhite:0 alpha:0.5]
                        forState:UIControlStateNormal];
    // More space on the right, because the arrow point is there.
    _nowKey.titleEdgeInsets = UIEdgeInsetsMake(-1, -2, 0, 5);
    [_nowKey addTarget:self action:@selector(openNow) forControlEvents:UIControlEventTouchUpInside];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)goBack {
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)openNow {
    TAOpenNowPlaying();
}

- (void)updateNowKey {
    BOOL hasSong = [TAPlayer shared].track != nil;
    if (hasSong && !_nowKey) [self makeNowKey];
    if (_nowKey) [self showNowKey:hasSong key:_nowKey];
}

// Put the key in the navigation bar or remove it. Do not replace a different right button.
- (void)showNowKey:(BOOL)want key:(UIButton *)key {
    BOOL have = self.navigationItem.rightBarButtonItem.customView == key;
    if (want && !have && !self.navigationItem.rightBarButtonItem)
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:key];
    if (!want && have) self.navigationItem.rightBarButtonItem = nil;
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    _visible = NO;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _visible = YES;
    [self updateNowKey];
    NSIndexPath *selected = _table.indexPathForSelectedRow;
    if (selected) [_table deselectRowAtIndexPath:selected animated:animated];
    [self playerChanged];
}

- (void)onPlayer {
    [self updateNowKey];
    if (_visible) [self playerChanged];
}

// Refresh only the rows of the track that changed (all track rows if there is no track).
- (void)onDownload:(NSNotification *)notification {
    NSString *vid = notification.userInfo[@"id"];
    for (id row in _table.visibleCells)
        if ([row isKindOfClass:[TATrackRow class]] &&
            (!vid || [[row track].vid isEqualToString:vid]))
            [row refresh];
}

- (void)libraryChanged {
    [_table reloadData];
}

- (void)playerChanged {
    for (id row in _table.visibleCells)
        if ([row isKindOfClass:[TATrackRow class]]) [row refresh];
}

- (UITableView *)makeTable {
    _table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    _table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _table.dataSource = self;
    _table.delegate = self;
    _table.rowHeight = TARowHeight;
    _table.backgroundColor = TASilver;
    _table.separatorStyle = UITableViewCellSeparatorStyleNone; // TARow draws its own line
    // iOS 15 and later add space above section headers. Remove it.
    if ([_table respondsToSelector:NSSelectorFromString(@"setSectionHeaderTopPadding:")])
        [_table setValue:@0 forKey:@"sectionHeaderTopPadding"];
    _table.sectionIndexColor = TAInk2;
    [self.view addSubview:_table];
    return _table;
}

// Subclasses with a table replace these two.
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return 0;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    return nil;
}

// The page for an empty list: picture, heading, one sentence and an optional key.
- (UIView *)emptyView:(NSString *)head
                 text:(NSString *)text
               button:(NSString *)button
               action:(SEL)action {
    UIView *page = [[UIView alloc] initWithFrame:self.view.bounds];
    page.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    page.backgroundColor = TASilver;
    CGFloat width = page.bounds.size.width;
    CGFloat top = roundf(page.bounds.size.height / 2 - 130);
    UIImageView *picture = [[UIImageView alloc] initWithImage:Picture(@"empty-songs")];
    picture.center = CGPointMake(width / 2, top + 45);
    [page addSubview:picture];
    UILabel *heading =
        MakeLabel(CGRectMake(20, top + 102, width - 40, 24), TABold(20), TAInk, TALift, 1);
    heading.text = head;
    heading.textAlignment = NSTextAlignmentCenter;
    [page addSubview:heading];
    UILabel *sentence =
        MakeLabel(CGRectMake(40, top + 130, width - 80, 40), TAFont(15), TAInk2, TALift, 1);
    sentence.text = text;
    sentence.numberOfLines = 2;
    sentence.textAlignment = NSTextAlignmentCenter;
    [page addSubview:sentence];
    if (button) {
        UIButton *key = TAKey(button, TAKeyPlain, self, action);
        key.titleLabel.font = TABold(15);
        key.frame = CGRectMake(roundf(width / 2 - 100), top + 186, 200, 44);
        [page addSubview:key];
    }
    return page;
}

// The action sheet of a song. `extra` are more items of the screen; `done` gets their index.
- (void)menuFor:(TATrack *)candidate from:(NSArray *)extra done:(void (^)(NSInteger))done {
    TALibrary *library = [TALibrary shared];
    TATrack *track = [library intern:candidate];
    TADownloads *downloads = [TADownloads shared];
    NSMutableArray *titles = [NSMutableArray array];
    NSMutableArray *actions = [NSMutableArray array];
    __weak TAVC *weakSelf = self;
    void (^add)(NSString *, dispatch_block_t) = ^(NSString *title, dispatch_block_t action) {
        [titles addObject:title];
        [actions addObject:[action copy]];
    };
    if (![[TAPlayer shared].track isEqual:track]) {
        add(Tr(@"Play Next"), ^{
            [[TAPlayer shared] playNext:@[ track ]];
            [TAToast show:Tr(@"Plays next")];
        });
        add(Tr(@"Add to Up Next"), ^{
            [[TAPlayer shared] enqueue:@[ track ]];
            [TAToast show:Tr(@"Added to Up Next")];
        });
    }
    add(Tr(@"Add to Mixtape…"), ^{
        if (weakSelf) TAAddToMixtape(@[ track ], weakSelf);
    });
    add(Tr(@"Start Radio"), ^{ [[TAPlayer shared] startRadio:track]; });
    if (!track.inLibrary)
        add(Tr(@"Add to Songs"), ^{ [library add:@[ track ]]; });
    else if (track.downloaded)
        add(Tr(@"Remove Download"), ^{ [downloads deleteFile:track]; });
    else if ([downloads progress:track] < 0)
        add(Tr(@"Download"), ^{ [downloads download:@[ track ]]; });
    NSUInteger ownCount = titles.count;
    [titles addObjectsFromArray:extra];
    ShowChoices(track.title, titles, track.inLibrary ? Tr(@"Delete Song") : nil, self.view,
                ^(NSInteger index) {
                    if (index < 0)
                        [library remove:track];
                    else if (index < (NSInteger)ownCount)
                        ((dispatch_block_t)actions[index])();
                    else if (done)
                        done(index - ownCount);
                });
}
@end
