// The Songs tab: all songs or all artists from A to Z, with the Shuffle row on top.
#import "TARows.h"

static const NSUInteger kSongsBeforeLetters = 30; // a short list has no letter headings

@implementation TASongsVC {
    TASegments *_segments; // Songs, Artists
    NSArray *_letters;     // the heading of each group
    NSArray *_groups;      // the songs or artists under each heading
    UIView *_emptyView;
}

- (void)viewDidLoad {
    self.title = Tr(@"Songs");
    [super viewDidLoad];
    [self makeTable];
    _segments = [[TASegments alloc] initWithItems:@[ Tr(@"Songs"), Tr(@"Artists") ] width:160];
    [_segments addTarget:self
                  action:@selector(segmentChanged)
        forControlEvents:UIControlEventValueChanged];
    self.navigationItem.titleView = _segments;
    UIButton *gear = TAKey(@"", TAKeyPlain, self, @selector(settings));
    gear.frame = CGRectMake(0, 0, 40, 31);
    [gear setImage:Picture(@"n-gear") forState:UIControlStateNormal];
    gear.imageEdgeInsets = UIEdgeInsetsMake(-1, 0, 0, 0);
    gear.accessibilityLabel = Tr(@"Settings");
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:gear];
    _emptyView =
        [self emptyView:Tr(@"No Songs Yet")
                   text:Tr(@"Find something on YouTube and tap + to put it on this iPhone.")
                 button:Tr(@"Search YouTube")
                 action:@selector(goSearch)];
    [self.view addSubview:_emptyView];
    [self group];
}

- (void)settings {
    [self.navigationController pushViewController:[TASettingsVC new] animated:YES];
}

- (void)goSearch {
    [[NSNotificationCenter defaultCenter] postNotificationName:@"TAGoTab" object:@0];
}

- (void)segmentChanged {
    [self group];
    [self.table reloadData];
    self.table.contentOffset = CGPointZero;
}

- (void)libraryChanged {
    [self group];
    [self.table reloadData];
}

- (BOOL)showsArtists {
    return _segments.index == 1;
}

#pragma mark - groups by first letter

// The letter under which a song or artist is listed. Accents do not count. A leading article does
// not count. Everything that does not start with A to Z goes under "#".
static NSString *IndexLetter(NSString *title) {
    NSString *name = [title stringByFoldingWithOptions:NSDiacriticInsensitiveSearch locale:nil];
    NSString *letter = name.length ? [[name substringToIndex:1] uppercaseString] : @"#";
    for (NSString *article in @[ @"The ", @"Der ", @"Die ", @"Das " ])
        if ([name hasPrefix:article] && name.length > article.length)
            letter = [[name substringWithRange:NSMakeRange(article.length, 1)] uppercaseString];
    unichar character = [letter characterAtIndex:0];
    if (character < 'A' || character > 'Z') letter = @"#";
    return letter;
}

- (void)group {
    NSMutableArray *letters = [NSMutableArray array], *groups = [NSMutableArray array];
    NSString *current = nil;
    for (id item in self.showsArtists ? [TALibrary shared].artists : [TALibrary shared].songs) {
        NSString *letter = IndexLetter(self.showsArtists ? item[0] : [item title]);
        if (![letter isEqualToString:current]) {
            // The list is sorted by the full title, so an article or an accent can bring an
            // earlier letter back. Then add the item to the group that exists.
            NSUInteger index = [letters indexOfObject:letter];
            if (index != NSNotFound) {
                [groups[index] addObject:item];
                continue;
            }
            [letters addObject:letter];
            [groups addObject:[NSMutableArray array]];
            current = letter;
        }
        [groups.lastObject addObject:item];
    }
    _letters = letters;
    _groups = groups;
    _emptyView.hidden = [TALibrary shared].songs.count > 0;
}

#pragma mark - table: section 0 is the Shuffle row, then one section for each letter

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return _letters.count + 1;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? (self.showsArtists || !_letters.count ? 0 : 1)
                        : [(NSArray *)_groups[section - 1] count];
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    return path.section == 0 ? 44 : TARowHeight;
}

- (BOOL)showsLetters {
    return [TALibrary shared].songs.count > kSongsBeforeLetters;
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    return section && self.showsLetters ? 22 : 0;
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    return section && self.showsLetters
               ? [[TASectionHead alloc] initWithTitle:_letters[section - 1]]
               : nil;
}

- (NSArray *)sectionIndexTitlesForTableView:(UITableView *)table {
    return self.showsLetters ? _letters : nil;
}

- (NSInteger)tableView:(UITableView *)table
    sectionForSectionIndexTitle:(NSString *)title
                        atIndex:(NSInteger)index {
    return index + 1;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    if (!path.section) return TAShuffleRow(table);
    id item = _groups[path.section - 1][path.row];
    if (self.showsArtists) {
        TARow *row = TACoverRow(table);
        [(TACoverView *)[row viewWithTag:TARowCoverTag] setTrack:item[1][0] size:TACoverSmall];
        row.textLabel.text = item[0];
        row.detailTextLabel.text = TASummary(item[1]);
        return row;
    }
    TATrackRow *row = TADequeueTrackRow(table);
    __weak TASongsVC *me = self;
    row.onHold = ^(TATrack *track) { [me menuFor:track from:nil done:nil]; };
    [row setTrack:item accessory:NO];
    return row;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    NSArray *songs = [TALibrary shared].songs;
    if (!path.section) {
        [[TAPlayer shared] playShuffled:songs source:Tr(@"songs")];
        TAOpenNowPlaying();
        return;
    }
    id item = _groups[path.section - 1][path.row];
    if (self.showsArtists) {
        [self openArtist:item[0]];
        return;
    }
    [[TAPlayer shared] play:songs from:[songs indexOfObject:item] source:Tr(@"songs")];
    TAOpenNowPlaying();
}

- (void)openArtist:(NSString *)name {
    NSArray * (^tracks)(void) = ^NSArray * {
        for (NSArray *artist in [TALibrary shared].artists)
            if ([artist[0] isEqualToString:name]) return artist[1];
        return @[];
    };
    [self.navigationController
        pushViewController:[[TATrackListVC alloc]
                               initWithTitle:name
                                      tracks:tracks
                                      source:[@"artist:" stringByAppendingString:name]]
                  animated:YES];
}

- (BOOL)tableView:(UITableView *)table canEditRowAtIndexPath:(NSIndexPath *)path {
    return path.section && !self.showsArtists;
}

- (void)tableView:(UITableView *)table
    commitEditingStyle:(UITableViewCellEditingStyle)style
     forRowAtIndexPath:(NSIndexPath *)path {
    [[TALibrary shared] remove:_groups[path.section - 1][path.row]];
}
@end
