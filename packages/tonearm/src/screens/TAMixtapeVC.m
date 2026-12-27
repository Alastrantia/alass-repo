// One mixtape: the cassette (tap it to play, its reels turn), Shuffle and Edit, and the songs.
#import "TARows.h"

static const double kReelStep = 0.09; // radians for each frame of the display link
static const double kSlowReel = 0.6;  // the left reel turns more slowly than the right one

@implementation TAMixtapeVC {
    TAPlaylist *_playlist;
    NSArray *_tracks;
    UIImageView *_leftReel, *_rightReel;
    UILabel *_nameLabel, *_infoLabel;
    UIButton *_editButton, *_shuffleButton;
    UIImageView *_labelField; // shows that you can edit the name
    CADisplayLink *_link;     // turns the reels; nil while they stand still
    BOOL _isVisible;
    double _reelAngle;
    BOOL _ignoresLibraryChanges; // set while this screen saves its own change
}

- (instancetype)initWithPlaylist:(TAPlaylist *)playlist {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _playlist = playlist;
        self.title = playlist.name;
    }
    return self;
}

// The name of this list for the player.
- (NSString *)sourceName {
    return [@"mix:" stringByAppendingString:_playlist.pid];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _tracks = [[TALibrary shared] tracksIn:_playlist];
    UITableView *table = [self makeTable];
    CGFloat width = self.view.bounds.size.width;
    self.navigationItem.titleView = [UIView new]; // no title in the bar: the label shows it
    table.tableHeaderView = [self makeHeader:width];
    _infoLabel = MakeLabel(CGRectMake(0, 0, width, 44), TAFont(13), TAInk2, TALift, 1);
    _infoLabel.textAlignment = NSTextAlignmentCenter;
    table.tableFooterView = _infoLabel;
    [self updateInfo];
}

- (UIView *)makeHeader:(CGFloat)width {
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 230)];
    UIImageView *gradient =
        [[UIImageView alloc] initWithImage:StretchedPicture(@"headgrad", 0, 0, 1, 0)];
    gradient.frame = header.bounds;
    [header addSubview:gradient];
    // Grey above the header, so that you see no gap when you pull down.
    UIView *above = [[UIView alloc] initWithFrame:CGRectMake(0, -400, width, 400)];
    above.backgroundColor = RGBColor(0x9a9c9f);
    [header addSubview:above];
    [header addSubview:[self makeCassette:width]];
    _shuffleButton = TAKey(Tr(@"Shuffle"), TAKeyPlain, self, @selector(shuffleAll));
    _editButton = TAKey(Tr(@"Edit"), TAKeyPlain, self, @selector(edit));
    // A smart tape cannot change, so it has no Edit key.
    NSArray *keys = _playlist.smart ? @[ _shuffleButton ] : @[ _shuffleButton, _editButton ];
    CGFloat keyWidth = 125;
    CGFloat x = roundf((width - keys.count * keyWidth - (keys.count - 1) * 10) / 2);
    for (UIButton *key in keys) {
        key.frame = CGRectMake(x, 188, keyWidth, 31);
        x += keyWidth + 10;
        [header addSubview:key];
    }
    return header;
}

- (UIImageView *)makeCassette:(CGFloat)width {
    UIImageView *tape = [[UIImageView alloc]
        initWithImage:Picture(([NSString stringWithFormat:@"tape%d", _playlist.color]))];
    tape.frame = CGRectMake(roundf(width / 2 - 130), 12, 260, 166);
    tape.userInteractionEnabled = YES;
    tape.isAccessibilityElement = YES;
    tape.accessibilityLabel = _playlist.name;
    tape.accessibilityTraits = UIAccessibilityTraitButton;
    [tape addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                       action:@selector(tapTape)]];
    _leftReel = [[UIImageView alloc] initWithImage:Picture(@"reel")];
    _leftReel.center = CGPointMake(89, 81.5);
    [tape addSubview:_leftReel];
    _rightReel = [[UIImageView alloc] initWithImage:Picture(@"reel")];
    _rightReel.center = CGPointMake(171, 81.5);
    [tape addSubview:_rightReel];
    _labelField = [[UIImageView alloc] initWithImage:StretchedPicture(@"labelfield", 7, 7, 7, 7)];
    _labelField.frame = CGRectMake(20, 13, 220, 26);
    _labelField.alpha = 0;
    [tape addSubview:_labelField];
    _nameLabel =
        MakeLabel(CGRectMake(27, 8, 206, 34), TAHand(21), RGBColor(0x23315c), nil, 0); // blue ink
    _nameLabel.adjustsFontSizeToFitWidth = YES;
    _nameLabel.minimumScaleFactor = 0.6;
    _nameLabel.text = _playlist.name;
    [tape addSubview:_nameLabel];
    return tape;
}

- (void)updateInfo {
    _infoLabel.text = _tracks.count ? TASummary(_tracks)
                                    : Tr(@"This tape is blank. Hold any song to record it here.");
    _shuffleButton.enabled = _tracks.count > 0;
}

#pragma mark - the reels

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _isVisible = YES;
    [self startOrStopReels];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    _isVisible = NO;
    [self startOrStopReels];
}

- (void)playerChanged {
    [super playerChanged];
    [self startOrStopReels];
}

// The reels turn while this tape plays. The display link keeps a strong reference to this screen,
// so it must stop when the screen goes away.
- (void)startOrStopReels {
    TAPlayer *player = [TAPlayer shared];
    BOOL turns = _isVisible && player.playing && !player.waiting &&
                 [player.source isEqualToString:self.sourceName];
    if (turns == (_link != nil)) return;
    [_link invalidate];
    _link = nil;
    if (!turns) return;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(turnReels:)];
    _link.frameInterval = 2; // 30 frames per second
    [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)turnReels:(CADisplayLink *)link {
    _reelAngle -= kReelStep;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _leftReel.layer.transform = CATransform3DMakeRotation(_reelAngle * kSlowReel, 0, 0, 1);
    _rightReel.layer.transform = CATransform3DMakeRotation(_reelAngle, 0, 0, 1);
    [CATransaction commit];
}

#pragma mark - actions

- (void)rename {
    AskForText(Tr(@"Rename Mixtape"), nil, _playlist.name, Tr(@"Name"), Tr(@"Save"),
               ^(NSString *name) {
                   _playlist.name = name;
                   _nameLabel.text = name;
                   self.title = name;
                   [[TALibrary shared] changed];
               });
}

// The cassette is the play key. While you edit, its label is a text field.
- (void)tapTape {
    if (self.table.editing) {
        [self rename];
        return;
    }
    TAPlayer *player = [TAPlayer shared];
    if (!_tracks.count) return;
    if ([player.source isEqualToString:self.sourceName] && player.track)
        [player toggle];
    else {
        player.shuffle = NO;
        [player play:_tracks from:0 source:self.sourceName];
    }
}

- (void)shuffleAll {
    [[TAPlayer shared] playShuffled:_tracks source:self.sourceName];
    TAOpenNowPlaying();
}

- (void)edit {
    BOOL on = !self.table.editing;
    [self.table setEditing:on animated:YES];
    [UIView animateWithDuration:0.25 animations:^{ _labelField.alpha = on; }];
    // Change the key to the "Done" look in place.
    [_editButton setTitleColor:on ? RGBColor(0x4a2b00) : TAInk forState:UIControlStateNormal];
    [_editButton setTitleShadowColor:on ? [UIColor colorWithWhite:1 alpha:0.4] : TALift
                            forState:UIControlStateNormal];
    NSString *image = on ? @"btn-done" : @"btn";
    [_editButton setBackgroundImage:StretchedPicture(image, 8, 7, 8, 7)
                           forState:UIControlStateNormal];
    [_editButton
        setBackgroundImage:StretchedPicture([image stringByAppendingString:@"-down"], 8, 7, 8, 7)
                  forState:UIControlStateHighlighted];
    [_editButton setTitle:on ? Tr(@"Done") : Tr(@"Edit") forState:UIControlStateNormal];
}

- (void)libraryChanged {
    if (_ignoresLibraryChanges) return;
    _tracks = [[TALibrary shared] tracksIn:_playlist];
    [self updateInfo];
    [self.table reloadData];
}

#pragma mark - table

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _tracks.count;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    TATrackRow *row = TADequeueTrackRow(table);
    __weak TAMixtapeVC *me = self;
    row.onHold = ^(TATrack *track) { [me showMenuFor:track]; };
    [row setTrack:_tracks[path.row] accessory:NO];
    return row;
}

// The song menu. On your own tape it can also remove the song from the tape.
- (void)showMenuFor:(TATrack *)track {
    if (_playlist.smart)
        [self menuFor:track from:nil done:nil];
    else
        [self menuFor:track
                 from:@[ Tr(@"Remove from This Mixtape") ]
                 done:^(NSInteger i) {
                     [_playlist.vids removeObject:track.vid];
                     [[TALibrary shared] changed];
                 }];
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [[TAPlayer shared] play:_tracks from:path.row source:self.sourceName];
    TAOpenNowPlaying();
}

- (BOOL)tableView:(UITableView *)table canEditRowAtIndexPath:(NSIndexPath *)path {
    return !_playlist.smart;
}

- (BOOL)tableView:(UITableView *)table canMoveRowAtIndexPath:(NSIndexPath *)path {
    return !_playlist.smart;
}

// Save a new order. The table shows it already, so do not reload.
- (void)saveTracks:(NSArray *)tracks {
    _tracks = tracks;
    _playlist.vids = [[tracks valueForKey:@"vid"] mutableCopy];
    _ignoresLibraryChanges = YES;
    [[TALibrary shared] changed];
    _ignoresLibraryChanges = NO;
}

- (void)tableView:(UITableView *)table
    moveRowAtIndexPath:(NSIndexPath *)from
           toIndexPath:(NSIndexPath *)to {
    NSMutableArray *tracks = [_tracks mutableCopy];
    id track = tracks[from.row];
    [tracks removeObjectAtIndex:from.row];
    [tracks insertObject:track atIndex:to.row];
    [self saveTracks:tracks];
}

- (void)tableView:(UITableView *)table
    commitEditingStyle:(UITableViewCellEditingStyle)style
     forRowAtIndexPath:(NSIndexPath *)path {
    NSMutableArray *tracks = [_tracks mutableCopy];
    [tracks removeObjectAtIndex:path.row];
    [self saveTracks:tracks];
    [table deleteRowsAtIndexPaths:@[ path ] withRowAnimation:UITableViewRowAnimationFade];
    [self updateInfo];
}
@end
