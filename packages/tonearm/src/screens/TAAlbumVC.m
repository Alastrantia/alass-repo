// The page of an album or playlist: the cover with its reflection, two keys, and the songs.
#import "TAScreens.h"

static const NSUInteger kConfirmAddLimit = 30; // ask before you add a longer list
static const int kMegabytesPerSong = 4;        // estimate for the download question

@implementation TAAlbumVC {
    TAAlbum *_album;
    BOOL _local;       // the album comes from the library
    BOOL _wholeLoaded; // the full page from YouTube replaced the library version
    UIActivityIndicatorView *_spinner;
    UILabel *_titleLabel, *_artistLabel, *_infoLabel, *_note;
    TACoverView *_cover, *_mirror;
    UIButton *_addButton, *_shuffleButton;
    UIView *_header;
}

- (instancetype)initWithAlbum:(TAAlbum *)album local:(BOOL)local {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _album = album;
        _local = local;
        self.title = album.title;
    }
    return self;
}

// The name of this list for the player.
- (NSString *)sourceName {
    return _album.sourceName;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UITableView *table = [self makeTable];
    table.rowHeight = 44;
    CGFloat width = self.view.bounds.size.width;
    self.navigationItem.titleView = [UIView new]; // no title in the bar: the header shows it
    [self buildHeader:width];
    table.tableHeaderView = _header;
    _spinner = [[UIActivityIndicatorView alloc]
        initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    _spinner.frame = CGRectMake(width / 2 - 10, 160, 20, 20);
    [table addSubview:_spinner];
    _note = MakeLabel(CGRectMake(20, 140, width - 40, 60), TABold(15), TAInk2, TALift, 1);
    _note.numberOfLines = 3;
    _note.textAlignment = NSTextAlignmentCenter;
    [table addSubview:_note];
    [self showAlbum];
    if (!_album.tracks) [self loadPage];
}

- (void)buildHeader:(CGFloat)width {
    _header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 115)];
    // Grey above the header, so that you see no gap when you pull down.
    UIView *above = [[UIView alloc] initWithFrame:CGRectMake(0, -400, width, 400)];
    above.backgroundColor = RGBColor(0x9a9c9f);
    [_header addSubview:above];
    UIImageView *gradient =
        [[UIImageView alloc] initWithImage:StretchedPicture(@"headgrad", 0, 0, 1, 0)];
    gradient.frame = _header.bounds;
    [_header addSubview:gradient];
    _cover = [[TACoverView alloc] initWithFrame:CGRectMake(10, 10, 90, 90)];
    [_header addSubview:_cover];
    // The reflection: the cover upside down, clipped to 14 points, with a fade over it.
    UIView *reflection = [[UIView alloc] initWithFrame:CGRectMake(10, 100, 90, 14)];
    reflection.clipsToBounds = YES;
    [_header addSubview:reflection];
    _mirror = [[TACoverView alloc] initWithFrame:CGRectMake(0, 0, 90, 90)];
    _mirror.transform = CGAffineTransformMakeScale(1, -1);
    [reflection addSubview:_mirror];
    UIImageView *fade =
        [[UIImageView alloc] initWithImage:StretchedPicture(@"reflect", 0, 0, 0, 0)];
    fade.frame = CGRectMake(0, 0, 90, 15);
    [reflection addSubview:fade];
    UIColor *lift = [UIColor colorWithWhite:1 alpha:0.5];
    CGFloat x = 110, textWidth = width - x - 10;
    _artistLabel = MakeLabel(CGRectMake(x, 8, textWidth, 16), TABold(13), TAInk, lift, 1);
    [_header addSubview:_artistLabel];
    _titleLabel =
        MakeLabel(CGRectMake(x, 23, textWidth, 36), TABold(15), RGBColor(0x232427), lift, 1);
    _titleLabel.numberOfLines = 2;
    [_header addSubview:_titleLabel];
    _infoLabel = MakeLabel(CGRectMake(x, 42, textWidth, 14), TAFont(11), TAInk, lift, 1);
    [_header addSubview:_infoLabel];
    _shuffleButton = TAKey(@"", TAKeyPlain, self, @selector(shuffleAll));
    _shuffleButton.frame = CGRectMake(width - 58, 77, 48, 31);
    [_shuffleButton setImage:Picture(@"n-shuffle") forState:UIControlStateNormal];
    _shuffleButton.imageEdgeInsets = UIEdgeInsetsMake(-1, 0, 0, 0);
    _shuffleButton.accessibilityLabel = Tr(@"Shuffle");
    [_header addSubview:_shuffleButton];
    _addButton = TAKey(Tr(@"Add All"), TAKeyPlain, self, @selector(addAll));
    _addButton.frame = CGRectMake(x, 77, MAX(100, _addButton.frame.size.width), 31);
    [_header addSubview:_addButton];
}

// Get the page from YouTube.
- (void)loadPage {
    [_spinner startAnimating];
    _note.text = nil;
    NSString *browseId = _album.browseId;
    TABackground(^{
        NSError *error = nil;
        TAAlbum *page = [TAYouTube page:browseId error:&error];
        TAMain(^{
            [_spinner stopAnimating];
            if (!page) {
                _note.text = error.localizedDescription;
                return;
            }
            // Keep what we know already if the page does not have it.
            if (!page.title) page.title = _album.title;
            if (!page.cover) page.cover = _album.cover;
            if (!page.artist) page.artist = _album.artist;
            _album = page;
            _local = NO;
            _wholeLoaded = YES;
            self.title = page.title;
            [self showAlbum];
            [self.table reloadData];
        });
    });
}

// Put the data of the album into the header.
- (void)showAlbum {
    _titleLabel.text = _album.title;
    _artistLabel.text = _album.artist;
    _infoLabel.text = _album.tracks
                          ? (_album.year ? [NSString stringWithFormat:@"%@, %@", _album.year,
                                                                      TASummary(_album.tracks)]
                                         : TASummary(_album.tracks))
                          : _album.year;
    // The title has one or two lines. The info line goes directly below it.
    CGSize size = [_titleLabel sizeThatFits:CGSizeMake(_titleLabel.frame.size.width, 100)];
    CGRect frame = _titleLabel.frame;
    frame.size.height = MIN(36, size.height);
    _titleLabel.frame = frame;
    frame = _infoLabel.frame;
    frame.origin.y = CGRectGetMaxY(_titleLabel.frame) + 1;
    _infoLabel.frame = frame;
    [_cover setURL:_album.cover vid:_album.firstVid size:TACoverLarge];
    [_mirror setURL:_album.cover vid:_album.firstVid size:TACoverLarge];
    [self updateButtons];
}

// "Full Album" shows for an album from the library. "Add All" hides when you have all songs.
- (void)updateButtons {
    BOOL haveAll = _album.tracks.count > 0;
    for (TATrack *track in _album.tracks)
        if (![[TALibrary shared] track:track.vid].inLibrary) haveAll = NO;
    _shuffleButton.enabled = _album.tracks.count > 0;
    BOOL canLoadMore = _local && !_wholeLoaded && _album.browseId;
    _addButton.hidden = _local && !canLoadMore ? YES : (haveAll && !canLoadMore);
    [_addButton setTitle:canLoadMore ? Tr(@"Full Album") : Tr(@"Add All")
                forState:UIControlStateNormal];
    _addButton.enabled = _shuffleButton.enabled;
}

- (void)addAll {
    if (_local && !_wholeLoaded) { // the key says "Full Album"
        [self loadPage];
        return;
    }
    if (_album.tracks.count > kConfirmAddLimit)
        AskForOK(
            Tr(@"Add Playlist?"),
            [NSString
                stringWithFormat:Tr(@"%@ will be added to a new mixtape%@."),
                                 TASummary(_album.tracks),
                                 TAPref(@"autoDownload")
                                     ? [NSString
                                           stringWithFormat:Tr(@" and downloaded (about %d MB)"),
                                                            (int)_album.tracks.count *
                                                                kMegabytesPerSong]
                                     : @""],
            Tr(@"Add"), ^{ [self addTracks]; });
    else
        [self addTracks];
}

- (void)addTracks {
    if ([_album.browseId hasPrefix:@"VL"]) { // a playlist becomes a mixtape
        TAPlaylist *playlist = [[TALibrary shared] newPlaylist:_album.title ?: @"YouTube Playlist"];
        [[TALibrary shared] add:_album.tracks to:playlist];
        [TAToast show:[NSString stringWithFormat:Tr(@"“%@” is now a mixtape"), playlist.name]];
    } else
        [[TALibrary shared] add:_album.tracks];
    [self updateButtons];
}

- (void)shuffleAll {
    [[TAPlayer shared] playShuffled:_album.tracks source:[self sourceName]];
    TAOpenNowPlaying();
}

- (void)libraryChanged {
    if (_local && !_wholeLoaded) {
        // The library makes new album objects. Find ours again, or leave if it is gone.
        TAAlbum *match = nil;
        for (TAAlbum *album in [TALibrary shared].albums)
            if (_album.browseId
                    ? [album.browseId isEqualToString:_album.browseId]
                    : [album.firstVid isEqualToString:_album.firstVid] ||
                          (!album.browseId && [album.title isEqualToString:_album.title])) {
                match = album;
                break;
            }
        if (!match) {
            if (self.navigationController.topViewController == self)
                [self.navigationController popViewControllerAnimated:YES];
            return;
        }
        _album = match;
        [self showAlbum];
    }
    [self updateButtons];
    [self.table reloadData];
}

#pragma mark - table

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _album.tracks.count;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    TATrackRow *row = [table dequeueReusableCellWithIdentifier:@"n"];
    if (!row) {
        row = [[TATrackRow alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"n"];
        row.compact = YES;
    }
    // Only an album page ("MPRE") has real track numbers. Other lists count from 1. Change a copy,
    // not the track of the library.
    TATrack *track = [_album.tracks[path.row] copy];
    track.number =
        [_album.browseId hasPrefix:@"MPRE"] && track.number ? track.number : (int)path.row + 1;
    __weak TAAlbumVC *me = self;
    row.onHold = ^(TATrack *held) { [me menuFor:held from:nil done:nil]; };
    row.backgroundColor = path.row % 2 ? TASilver : RGBColor(0xdfe0e2);
    [row setTrack:track accessory:!_local];
    return row;
}

// iOS 6 keeps the row colour only if you set it here too.
- (void)tableView:(UITableView *)table
      willDisplayCell:(UITableViewCell *)cell
    forRowAtIndexPath:(NSIndexPath *)path {
    cell.backgroundColor = path.row % 2 ? TASilver : RGBColor(0xdfe0e2);
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [[TAPlayer shared] play:_album.tracks from:path.row source:[self sourceName]];
    TAOpenNowPlaying();
}
@end
