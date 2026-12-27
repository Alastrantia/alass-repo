// The Search tab: the trending list, the suggestions while you type, and the results from YouTube.
#import "TARows.h"

static const NSTimeInterval kSuggestDelay = 0.35; // do not ask YouTube after each key
static const NSUInteger kRecentSearchLimit = 12;
static const NSInteger kRowsBeforeNextPage = 4; // load more when this row from the end appears
static const CGFloat kNowKeyWidth = 66;
static const CGFloat kTabBarHeight = 49;

@interface TASearchVC () <UITextFieldDelegate>
@end

@implementation TASearchVC {
    UITextField *_textField;
    TASegments *_segments;          // Songs, Albums, Videos
    UIView *_bar, *_scope, *_field; // the top bar, the segment bar, the search field
    UIControl *_dim;                // the shade over the page while you type
    UIButton *_cancel, *_nowKey;
    NSArray *_results[3], *_suggestions;   // results: one list for each segment
    NSString *_nextPageTokens[3], *_query; // query is nil until you search
    TAAlbum *_chart;                       // the trending list
    BOOL _editing, _busy;                  // busy: a result page is on its way
    int _generation;                       // answers to an older request are ignored
    UIActivityIndicatorView *_spinner;
    UILabel *_note;
}

- (void)viewDidLoad {
    self.title = Tr(@"Search");
    [super viewDidLoad];
    CGFloat width = self.view.bounds.size.width;
    UITableView *table = [self makeTable];
    table.frame = CGRectMake(0, 44, width, self.view.bounds.size.height - 44);
    [self buildSearchBar:width];
    [self buildScopeBar:width];
    _spinner = [[UIActivityIndicatorView alloc]
        initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    _spinner.frame = CGRectMake(width / 2 - 10, 110, 20, 20);
    [table addSubview:_spinner];
    _note = MakeLabel(CGRectMake(20, 100, width - 40, 60), TABold(15), TAInk2, TALift, 1);
    _note.textAlignment = NSTextAlignmentCenter;
    _note.numberOfLines = 3;
    [table addSubview:_note];
    _dim = [[UIControl alloc] initWithFrame:table.frame];
    _dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.75];
    _dim.alpha = 0;
    [_dim addTarget:self action:@selector(endEdit) forControlEvents:UIControlEventTouchDown];
    [self.view insertSubview:_dim belowSubview:_bar];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(keyboardWillMove:)
                   name:UIKeyboardWillShowNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(keyboardWillMove:)
                   name:UIKeyboardWillHideNotification
                 object:nil];
    [self loadChart];
}

// This screen has its own top bar. The text field never leaves this bar: if you remove it from the
// window, even for a moment, iOS closes the keyboard.
- (void)buildSearchBar:(CGFloat)width {
    _bar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 44)];
    [_bar addSubview:[[UIImageView alloc] initWithImage:Picture(@"navbar")]];
    UIImageView *shadow =
        [[UIImageView alloc] initWithImage:StretchedPicture(@"navbar-shadow", 0, 0, 0, 0)];
    shadow.frame = CGRectMake(0, 44, width, 6);
    [_bar addSubview:shadow];
    [self.view addSubview:_bar];
    _field = [[UIView alloc] initWithFrame:CGRectMake(6, 6, width - 12, 31)];
    [_bar addSubview:_field];
    UIImageView *background =
        [[UIImageView alloc] initWithImage:StretchedPicture(@"searchfield", 15, 15, 15, 15)];
    background.frame = _field.bounds;
    background.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_field addSubview:background];
    UIImageView *magnifier = [[UIImageView alloc] initWithImage:Picture(@"mag")];
    magnifier.frame = CGRectMake(9, 7, 16, 16);
    [_field addSubview:magnifier];
    _textField =
        [[UITextField alloc] initWithFrame:CGRectMake(30, 0, _field.bounds.size.width - 36, 31)];
    _textField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _textField.font = TAFont(15);
    _textField.attributedPlaceholder =
        [[NSAttributedString alloc] initWithString:Tr(@"Search YouTube")
                                        attributes:@{
                                            NSForegroundColorAttributeName : RGBColor(0x85888c),
                                            NSFontAttributeName : TAFont(15)
                                        }];
    _textField.textColor = [UIColor blackColor];
    _textField.delegate = self;
    _textField.returnKeyType = UIReturnKeySearch;
    _textField.autocorrectionType = UITextAutocorrectionTypeNo;
    _textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    _textField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    _textField.enablesReturnKeyAutomatically = YES;
    [_textField addTarget:self
                   action:@selector(textChanged)
         forControlEvents:UIControlEventEditingChanged];
    [_field addSubview:_textField];
    _cancel = TAKey(Tr(@"Cancel"), TAKeyPlain, self, @selector(endEdit));
    _cancel.frame = CGRectMake(width, 6, _cancel.frame.size.width, 31); // outside, at the right
    [_bar addSubview:_cancel];
}

// The bar with the three segments. It becomes the table header when there is a query.
- (void)buildScopeBar:(CGFloat)width {
    _scope = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 44)];
    UIImageView *background = [[UIImageView alloc] initWithImage:Picture(@"searchbar")];
    background.frame = _scope.bounds;
    [_scope addSubview:background];
    _segments = [[TASegments alloc] initWithItems:@[ Tr(@"Songs"), Tr(@"Albums"), Tr(@"Videos") ]
                                            width:width - 20];
    _segments.frame = CGRectMake(10, 7, width - 20, 30);
    [_segments addTarget:self
                  action:@selector(segmentChanged)
        forControlEvents:UIControlEventValueChanged];
    [_scope addSubview:_segments];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    if (!_chart && !_query) [self loadChart]; // the last try failed: try again
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_textField resignFirstResponder];
    if (self.navigationController.topViewController != self)
        [self.navigationController setNavigationBarHidden:NO animated:animated];
}

#pragma mark - the top bar

// TAVC gives us the "Now Playing" key. We put it into our own bar.
- (void)showNowKey:(BOOL)want key:(UIButton *)key {
    _nowKey = key;
    if (key.superview != _bar) {
        key.frame = CGRectMake(320 - kNowKeyWidth - 5, 6, kNowKeyWidth, 31);
        [_bar addSubview:key];
    }
    key.hidden = !want;
    [self layoutBar];
}

// Make the search field shorter to give space to the Cancel key or the Now Playing key.
- (void)layoutBar {
    CGFloat width = 320;
    CGFloat cancelWidth = _cancel.frame.size.width;
    CGFloat room = _editing ? cancelWidth + 5 : _nowKey && !_nowKey.hidden ? kNowKeyWidth + 5 : 0;
    _nowKey.alpha = _editing ? 0 : 1;
    _field.frame = CGRectMake(6, 6, width - 12 - room, 31);
    _cancel.frame = CGRectMake(_editing ? width - cancelWidth - 6 : width + 4, 6, cancelWidth, 31);
}

- (void)keyboardWillMove:(NSNotification *)note {
    CGFloat overlap =
        [note.name isEqualToString:UIKeyboardWillShowNotification]
            ? [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue].size.height - kTabBarHeight
            : 0;
    self.table.contentInset = self.table.scrollIndicatorInsets =
        UIEdgeInsetsMake(0, 0, MAX(0, overlap), 0);
}

#pragma mark - state

- (void)loadChart {
    if (!_query) [_spinner startAnimating];
    TABackground(^{
        TAAlbum *chart = [TAYouTube chart];
        TAMain(^{
            if (chart) _chart = chart;
            if (_query) return;
            [_spinner stopAnimating];
            _note.text = chart || _editing ? nil : Tr(@"No connection to the internet.");
            if (!_editing) [self updatePage];
        });
    });
}

// Everything on this page follows from the state.
- (void)updatePage {
    BOOL suggesting = self.showsSuggestions;
    self.table.tableHeaderView = _query && !suggesting ? _scope : nil;
    _spinner.alpha = _editing ? 0 : 1;
    if (_editing) _note.text = nil;
    [UIView animateWithDuration:0.2 animations:^{ _dim.alpha = _editing && !suggesting ? 1 : 0; }];
    [self.table reloadData];
}

// With nothing to suggest, the page stays where it is, under the shade.
- (BOOL)showsSuggestions {
    return _editing && self.suggestions.count;
}

- (NSArray *)results {
    return _query ? _results[_segments.index] : _chart.tracks;
}

// The words to suggest: from YouTube, or your recent searches.
- (NSArray *)suggestions {
    return _textField.text.length ? (_suggestions
                                         ?: ([_textField.text isEqualToString:_query]
                                                 ? [TALibrary shared].recentSearches
                                                 : nil))
                                  : [TALibrary shared].recentSearches;
}

- (BOOL)showsAlbums {
    return _query && _segments.index == 1;
}

#pragma mark - the text field

- (void)textFieldDidBeginEditing:(UITextField *)textField {
    _editing = YES;
    [UIView animateWithDuration:0.25 animations:^{ [self layoutBar]; }];
    [self textChanged];
    [self updatePage];
    self.table.contentOffset = CGPointZero;
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    _editing = NO;
    _suggestions = nil;
    _textField.text = _query;
    [UIView animateWithDuration:0.25 animations:^{ [self layoutBar]; }];
    [self updatePage];
    self.table.contentOffset = CGPointZero;
}

- (void)endEdit {
    [_textField resignFirstResponder];
}

- (BOOL)textFieldShouldClear:(UITextField *)textField {
    [self forgetSearch];
    TAMain(^{ [self textChanged]; }); // the field is empty only after this method returns
    return YES;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self searchFor:textField.text];
    return YES;
}

- (void)textChanged {
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(loadSuggestions)
                                               object:nil];
    if (!_textField.text.length)
        _suggestions = nil;
    else
        [self performSelector:@selector(loadSuggestions) withObject:nil afterDelay:kSuggestDelay];
    [self updatePage];
}

- (void)loadSuggestions {
    NSString *text = _textField.text;
    // A pasted YouTube link has nothing to suggest.
    if (!_editing || text.length < 2 || [text rangeOfString:@"youtu"].length) return;
    TABackground(^{
        NSArray *words = [TAYouTube suggest:text];
        TAMain(^{
            if ([_textField.text isEqualToString:text] && _editing) {
                _suggestions = words;
                [self updatePage];
            }
        });
    });
}

#pragma mark - search

- (void)forgetSearch {
    _query = nil;
    _generation++;
    _busy = NO;
    [_spinner stopAnimating];
    for (int i = 0; i < 3; i++) {
        _results[i] = nil;
        _nextPageTokens[i] = nil;
    }
}

- (void)searchFor:(NSString *)q {
    q = [q stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!q.length) return;
    NSString *playlistId = [TAYouTube playlistIdFromText:q];
    NSString *videoId = [TAYouTube videoIdFromText:q];
    // A link to a video in a playlist plays the video.
    if (playlistId && !videoId) {
        [self openPlaylist:playlistId];
        return;
    }
    if (videoId) {
        [self playVideo:videoId];
        return;
    }
    [self forgetSearch];
    _query = q;
    _textField.text = q;
    [_textField resignFirstResponder];
    [self rememberSearch:q];
    [self loadResults:NO];
}

- (void)openPlaylist:(NSString *)playlistId {
    [_textField resignFirstResponder];
    TAAlbum *playlist = [TAAlbum new];
    playlist.browseId = [@"VL" stringByAppendingString:playlistId]; // "VL" = playlist page
    playlist.title = @"YouTube Playlist";
    [self.navigationController pushViewController:[[TAAlbumVC alloc] initWithAlbum:playlist
                                                                             local:NO]
                                         animated:YES];
}

- (void)playVideo:(NSString *)videoId {
    [_textField resignFirstResponder];
    TABackground(^{
        TATrack *track = [TAYouTube trackInfo:videoId];
        TAMain(^{
            if (track) {
                [[TAPlayer shared] play:@[ track ] from:0 source:nil];
                TAOpenNowPlaying();
            } else
                ShowAlert(Tr(@"Video Not Found"),
                          Tr(@"YouTube has nothing to play under this link."));
        });
    });
}

- (void)rememberSearch:(NSString *)query {
    NSMutableArray *recent =
        [[TALibrary shared].recentSearches mutableCopy] ?: [NSMutableArray array];
    [recent removeObject:query];
    [recent insertObject:query atIndex:0];
    if (recent.count > kRecentSearchLimit) [recent removeLastObject];
    [TALibrary shared].recentSearches = recent;
}

- (void)segmentChanged {
    self.table.contentOffset = CGPointZero;
    if (!_results[_segments.index])
        [self loadResults:NO];
    else {
        _note.text = _results[_segments.index].count ? nil : Tr(@"Nothing found.");
        [self updatePage];
    }
}

// Get the first page of the selected segment, or the next page if more is YES.
- (void)loadResults:(BOOL)more {
    int kind = (int)_segments.index;
    int generation = ++_generation;
    NSString *query = _query;
    NSString *token = more ? _nextPageTokens[kind] : nil;
    if (more && !token) return;
    _busy = YES;
    _note.text = nil;
    if (!more) [_spinner startAnimating];
    [self updatePage];
    TABackground(^{
        NSError *error = nil;
        NSString *next = token;
        NSArray *found = [TAYouTube search:query kind:(TASearchKind)kind more:&next error:&error];
        TAMain(^{
            if (generation != _generation || ![query isEqualToString:_query]) return;
            _busy = NO;
            [_spinner stopAnimating];
            _nextPageTokens[kind] = found.count ? next : nil;
            _results[kind] =
                more ? [_results[kind] arrayByAddingObjectsFromArray:found ?: @[]] : found;
            if (!_results[kind].count)
                _note.text = error ? error.localizedDescription : Tr(@"Nothing found.");
            if (!_editing) [self updatePage];
        });
    });
}

#pragma mark - table

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return self.showsSuggestions ? self.suggestions.count : self.results.count;
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    return self.showsSuggestions ? 44 : TARowHeight;
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    return [self sectionTitle] ? 22 : 0;
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    return [self sectionTitle] ? [[TASectionHead alloc] initWithTitle:[self sectionTitle]] : nil;
}

- (NSString *)sectionTitle {
    return self.showsSuggestions ? (_textField.text.length ? nil : Tr(@"Recent Searches"))
           : !_query && _chart   ? Tr(@"Trending Now")
                                 : nil;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    if (self.showsSuggestions) {
        TARow *row = [table dequeueReusableCellWithIdentifier:@"w"]
                         ?: [[TARow alloc] initWithStyle:UITableViewCellStyleDefault
                                         reuseIdentifier:@"w"];
        row.textLabel.text = self.suggestions[path.row];
        return row;
    }
    if (self.showsAlbums) {
        TARow *row = TACoverRow(table);
        TAAlbum *album = self.results[path.row];
        [(TACoverView *)[row viewWithTag:TARowCoverTag] setURL:album.cover
                                                           vid:nil
                                                          size:TACoverSmall];
        row.textLabel.text = album.title;
        row.detailTextLabel.text = album.artist;
        return row;
    }
    TATrackRow *row = TADequeueTrackRow(table);
    __weak TASearchVC *me = self;
    row.onHold = ^(TATrack *track) { [me menuFor:track from:nil done:nil]; };
    [row setTrack:self.results[path.row] accessory:YES];
    // Near the end of the results: get the next page. Not now, because that reloads the table.
    if (_query && !_busy && path.row == (NSInteger)self.results.count - kRowsBeforeNextPage &&
        _nextPageTokens[_segments.index])
        TAMain(^{
            if (!_busy) [self loadResults:YES];
        });
    return row;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    if (self.showsSuggestions) {
        [self searchFor:self.suggestions[path.row]];
        return;
    }
    if (self.showsAlbums) {
        [self.navigationController
            pushViewController:[[TAAlbumVC alloc] initWithAlbum:self.results[path.row] local:NO]
                      animated:YES];
        return;
    }
    // A search result plays alone. A trending song plays with the list after it.
    if (_query)
        [[TAPlayer shared] play:@[ self.results[path.row] ] from:0 source:@"search"];
    else
        [[TAPlayer shared] play:_chart.tracks from:path.row source:@"chart"];
    TAOpenNowPlaying();
}
@end
