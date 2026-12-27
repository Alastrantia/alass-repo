// The player. Front: the cover, turntable and meters (swipe), the position line, back / play /
// next, and the volume. Back: the queue. All about the song is in the menu behind a tap on the
// cover.
#import "TAScreens.h"
#import "TADeck.h"
#import "TALyricsView.h"
#import "TAMarquee.h"
#import "TAMeters.h"
#import "TANoAnimation.h"
#import "TAQueue.h"
#import "TASlider.h"
#import <CoreMotion/CoreMotion.h>
#import <MediaPlayer/MediaPlayer.h>

enum { kCoverPage, kDeckPage, kMeterPage, kPageCount };

static const CGFloat kBarHeight = 44;   // the title bar
static const CGFloat kPlateHeight = 96; // the metal plate with the keys, at the bottom
static const CGFloat kCoverSize = 320;
static const CGFloat kVolumeWidth = 278;
static const CGFloat kVolumeWidthWithRoute = 234; // makes room for the AirPlay key
static const int kFramesPerTextUpdate = 6;        // 10 times per second is enough for text
static const NSTimeInterval kDotsTime = 2;        // the page dots stay this long

@interface TANowVC () <UIScrollViewDelegate>
@end

CGFloat TADeckHeight(void) {
    return AppHeight() - kBarHeight - kPlateHeight;
}

@implementation TANowVC {
    UIView *_bar, *_art, *_front, *_plate, *_dots;
    TALyricsView *_lyrics;
    TAMarquee *_titleLine;
    UILabel *_artistLine, *_elapsed, *_remaining;
    UIButton *_flipButton, *_playButton;
    UIImageView *_thumb, *_knobLight; // the small cover on the flip key, the shine on the knob
    UIScrollView *_pages;
    TACoverView *_cover;
    UIImageView *_reflection; // below the cover, only on the tall screen of the iPhone 5
    TADeck *_deck;
    TAMeters *_meters;
    TAQueue *_queue;
    TASlider *_scrubber, *_volumeSlider;
    MPVolumeView *_routeView; // the AirPlay key
    UIActivityIndicatorView *_spinner;
    CADisplayLink *_link;
    CMMotionManager *_motion;
    double _lastTick, _tilt, _platterSpeed;
    int _frame, _page;
    BOOL _visible;
    BOOL _flipped;      // the queue shows
    NSString *_videoId; // the song that is on the screen
}

// There is only one player screen. An iPhone 4 needs 0.5 s to make it, too long to do it each time.
+ (instancetype)shared {
    static TANowVC *screen;
    if (!screen) screen = [self new];
    return screen;
}

- (void)loadView {
    self.view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, AppHeight())];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    // iOS 7 and later put the view under the bars without this. iOS 6 does not have the property.
    if ([self respondsToSelector:NSSelectorFromString(@"setEdgesForExtendedLayout:")])
        [self setValue:@0 forKey:@"edgesForExtendedLayout"];
    self.view.backgroundColor = [UIColor blackColor];
    // The order is important: the bar covers the art, and the scrubber covers the plate.
    [self buildArt];
    [self buildPlate];
    [self buildScrubber];
    [self buildTitleBar];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(playerChanged) name:TAPlayerChanged object:nil];
    [center addObserver:self selector:@selector(volumeMoved) name:TAVolumeChanged object:nil];
    [center addObserver:self
               selector:@selector(becameActive)
                   name:UIApplicationDidBecomeActiveNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(stopAnimations)
                   name:UIApplicationWillResignActiveNotification
                 object:nil];
#if !TARGET_OS_MACCATALYST
    _motion = [CMMotionManager new];
    _motion.accelerometerUpdateInterval = 1 / 30.0;
#endif
    [self showPage:(int)[[NSUserDefaults standardUserDefaults] integerForKey:@"nowPage"]];
}

// The area with three pages. The queue is on its back.
- (void)buildArt {
    CGFloat width = 320, height = TADeckHeight();
    _art = [[UIView alloc] initWithFrame:CGRectMake(0, kBarHeight, width, height)];
    _art.backgroundColor = [UIColor blackColor];
    [self.view addSubview:_art];
    _front = [[UIView alloc] initWithFrame:_art.bounds];
    _front.clipsToBounds = YES;
    [_art addSubview:_front];
    _pages = [[UIScrollView alloc] initWithFrame:_front.bounds];
    _pages.pagingEnabled = YES;
    _pages.contentSize = CGSizeMake(kPageCount * width, height);
    _pages.showsHorizontalScrollIndicator = NO;
    _pages.delegate = self;
    _pages.backgroundColor = [UIColor blackColor];
    [_front addSubview:_pages];
    if (height > kCoverSize) {
        CGRect frame = CGRectMake(0, kCoverSize, width, height - kCoverSize);
        _reflection = [[UIImageView alloc] initWithFrame:frame];
        _reflection.contentMode = UIViewContentModeTop;
        [_pages addSubview:_reflection];
    }
    _cover = [[TACoverView alloc] initWithFrame:CGRectMake(0, 0, kCoverSize, kCoverSize)];
    [_pages addSubview:_cover];
    _deck = [[TADeck alloc] initWithFrame:CGRectMake(kDeckPage * width, 0, width, height)];
    [_pages addSubview:_deck];
    _meters = [[TAMeters alloc] initWithFrame:CGRectMake(kMeterPage * width, 0, width, height)];
    [_pages addSubview:_meters];
    __weak TANowVC *me = self;
    _deck.onToggle = ^{ [me toggleVinyl]; };
    _deck.onSeek = ^(double fraction) {
        TAPlayer *player = [TAPlayer shared];
        [player seek:fraction * player.duration];
    };
    [_pages
        addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                     action:@selector(tapArt:)]];
    _spinner = [[UIActivityIndicatorView alloc]
        initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    _spinner.center = CGPointMake(160, 160);
    _spinner.userInteractionEnabled = NO;
    [_front addSubview:_spinner];
    _lyrics = [[TALyricsView alloc] initWithFrame:_front.bounds];
    _lyrics.hidden = YES;
    [_pages addSubview:_lyrics];
    [self buildDots];
}

- (void)buildDots {
    _dots = [[UIView alloc] initWithFrame:CGRectMake(139, _front.bounds.size.height - 17, 42, 14)];
    _dots.userInteractionEnabled = NO;
    [_front addSubview:_dots];
    for (int i = 0; i < kPageCount; i++) {
        UIImageView *dot = [[UIImageView alloc] initWithImage:Picture(@"dot")
                                             highlightedImage:Picture(@"dot-on")];
        dot.center = CGPointMake(7 + i * 14, 7);
        [_dots addSubview:dot];
    }
}

// The plate at the bottom: the two times, the three keys and the volume.
- (void)buildPlate {
    CGFloat height = self.view.bounds.size.height;
    _plate = [[UIView alloc] initWithFrame:CGRectMake(0, height - kPlateHeight, 320, kPlateHeight)];
    _plate.autoresizingMask = UIViewAutoresizingFlexibleTopMargin;
    [_plate addSubview:[[UIImageView alloc] initWithImage:Picture(@"faceplate")]];
    [self.view addSubview:_plate];
    UIColor *ink = RGBColor(0xa9abb0), *shadow = [UIColor blackColor];
    _elapsed = MakeLabel(CGRectMake(9, 11, 46, 16), TABold(12), ink, shadow, -1);
    [_plate addSubview:_elapsed];
    _remaining = MakeLabel(CGRectMake(265, 11, 46, 16), TABold(12), ink, shadow, -1);
    _remaining.textAlignment = NSTextAlignmentRight;
    [_plate addSubview:_remaining];
    [_plate addSubview:TAIcon(@"t-prev", @"t-prev-down", CGRectMake(56, 13, 64, 44), self,
                              @selector(prev))];
    _playButton =
        TAIcon(@"t-play", @"t-play-down", CGRectMake(128, 13, 64, 44), self, @selector(toggle));
    [_plate addSubview:_playButton];
    [_plate addSubview:TAIcon(@"t-next", @"t-next-down", CGRectMake(200, 13, 64, 44), self,
                              @selector(next))];
    [self buildVolume];
}

- (void)buildVolume {
    UIImageView *icon = [[UIImageView alloc] initWithImage:Picture(@"vol-icon")];
    icon.center = CGPointMake(15, 73);
    [_plate addSubview:icon];
    _volumeSlider = [[TASlider alloc] initWithFrame:CGRectMake(32, 58, kVolumeWidth, 30)
                                                min:@"vol-min"
                                                max:@"vol-max"
                                               knob:@"knob"
                                                cap:5];
    _volumeSlider.reach = UIEdgeInsetsMake(-4, -10, -6, -6);
    _volumeSlider.grab = _volumeSlider.reach;
    _volumeSlider.accessibilityLabel = Tr(@"Volume");
    [_volumeSlider addTarget:self
                      action:@selector(volume)
            forControlEvents:UIControlEventValueChanged];
    [_plate addSubview:_volumeSlider];
    _knobLight = [[UIImageView alloc] initWithImage:Picture(@"knob-light")];
    _knobLight.layer.anchorPoint = CGPointMake(0.5, 29.0 / 60); // the centre of the knob
    _knobLight.center = CGPointMake(15, 14.5);
    [_volumeSlider.knob addSubview:_knobLight];
#if !TARGET_OS_MACCATALYST
    // The AirPlay key of Apple, with our images. It shows only when there is a speaker to select.
    _routeView = [[MPVolumeView alloc] initWithFrame:CGRectMake(272, 53, 44, 40)];
    _routeView.showsVolumeSlider = NO;
    _routeView.showsRouteButton = YES;
    [_plate addSubview:_routeView];
    // While a volume view with a slider is in the window, iOS does not show its large volume
    // picture. Keep this one out of sight.
    MPVolumeView *hidden = [[MPVolumeView alloc] initWithFrame:CGRectMake(-200, -200, 100, 20)];
    [self.view addSubview:hidden];
    [_routeView setRouteButtonImage:Picture(@"airplay") forState:UIControlStateNormal];
    [_routeView setRouteButtonImage:Picture(@"airplay-down") forState:UIControlStateHighlighted];
    [_routeView setRouteButtonImage:Picture(@"airplay-on") forState:UIControlStateSelected];
#endif
}

// The position line sits on the top edge of the plate.
- (void)buildScrubber {
    CGFloat height = self.view.bounds.size.height;
    _scrubber = [[TASlider alloc] initWithFrame:CGRectMake(0, height - kPlateHeight - 13, 320, 32)
                                            min:@"pos-min"
                                            max:@"pos-max"
                                           knob:@"pos-knob"
                                            cap:0];
    _scrubber.autoresizingMask = UIViewAutoresizingFlexibleTopMargin;
    _scrubber.accessibilityLabel = Tr(@"Position");
    _scrubber.reach = UIEdgeInsetsMake(5, 0, 5, 0);
    _scrubber.grab = UIEdgeInsetsMake(-10, 0, 2, 0);
    [_scrubber addTarget:self
                  action:@selector(scrubbing)
        forControlEvents:UIControlEventValueChanged];
    [_scrubber addTarget:self
                  action:@selector(scrubbed)
        forControlEvents:UIControlEventEditingDidEnd];
    [self.view addSubview:_scrubber];
}

// The top bar: Back, the title and artist, and the key that turns the art over.
- (void)buildTitleBar {
    _bar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 44)];
    [_bar addSubview:[[UIImageView alloc] initWithImage:Picture(@"navbar-k")]];
    UIImageView *shadow =
        [[UIImageView alloc] initWithImage:StretchedPicture(@"navbar-shadow", 0, 0, 0, 0)];
    shadow.frame = CGRectMake(0, 44, 320, 6);
    [_bar addSubview:shadow];
    [self.view addSubview:_bar];
    UIButton *back = TAKey(@"", TAKeyDarkBack, self, @selector(close));
    back.frame = CGRectMake(5, 7, 46, 31);
    [back setImage:Picture(@"n-back") forState:UIControlStateNormal];
    back.imageEdgeInsets = UIEdgeInsetsMake(-2, 5, 0, 0);
    back.accessibilityLabel = Tr(@"Back");
    [_bar addSubview:back];
    _flipButton = TAKey(@"", TAKeyDark, self, @selector(flip));
    _flipButton.frame = CGRectMake(320 - 45, 7, 40, 31);
    [_flipButton setImage:Picture(@"n-list") forState:UIControlStateNormal];
    _flipButton.imageEdgeInsets = UIEdgeInsetsMake(-2, 0, 0, 0);
    _flipButton.accessibilityLabel = Tr(@"Up Next");
    [_bar addSubview:_flipButton];
    _thumb = [[UIImageView alloc] initWithFrame:CGRectMake(7, 2, 26, 26)];
    _thumb.hidden = YES;
    [_flipButton addSubview:_thumb];
    _titleLine = [[TAMarquee alloc] initWithFrame:CGRectMake(56, 4, 212, 20)];
    [_bar addSubview:_titleLine];
    _artistLine = MakeLabel(CGRectMake(56, 23, 212, 16), TABold(12), RGBColor(0xa9abb0),
                            [UIColor blackColor], -1);
    _artistLine.textAlignment = NSTextAlignmentCenter;
    _artistLine.adjustsFontSizeToFitWidth = YES;
    _artistLine.minimumScaleFactor = 0.84;
    [_bar addSubview:_artistLine];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _visible = YES;
    [self startAnimations];
    [self update];
    [self paged];
    [self volumeMoved];
    [self fitVolumeSlider];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    // Tell the user once that the cover has a menu.
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (![defaults boolForKey:@"hintCover"]) {
        [defaults setBool:YES forKey:@"hintCover"];
        [TAToast show:Tr(@"Tap the cover for lyrics, mixtapes and more.")];
    }
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    _visible = NO;
    [self stopAnimations];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    if (self.isMovingFromParentViewController) { // the next time, start with the front
        [self showQueue:NO animated:NO];
        [self showLyrics:NO];
    }
}

- (void)playerChanged {
    if (_visible) [self update];
}

- (void)becameActive {
    if (_visible) [self startAnimations];
}

// The display link runs only while this screen shows and the app is active.
- (void)startAnimations {
    [self stopAnimations];
    _lastTick = 0;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
    [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
#if !TARGET_OS_MACCATALYST
    [_motion startAccelerometerUpdates];
#endif
}

- (void)stopAnimations {
    [_link invalidate];
    _link = nil;
    [_motion stopAccelerometerUpdates];
}

#pragma mark - drawing

- (void)tick:(CADisplayLink *)link {
    double now = CACurrentMediaTime();
    double seconds = _lastTick ? MIN(0.1, now - _lastTick) : 0.016;
    _lastTick = now;
    _frame++;
    TAPlayer *player = [TAPlayer shared];
    double position = player.position, duration = player.duration;
    BOOL playing = player.playing && !player.waiting;
    double target = playing ? player.engine.speed : 0;
    // The platter has weight: it starts and stops slowly.
    _platterSpeed += (target - _platterSpeed) * MIN(1, seconds * (target > _platterSpeed ? 6 : 4));
    if (fabs(target - _platterSpeed) < 0.004) _platterSpeed = target;
    // Draw only the page that you can see.
    if (!_flipped && _page == kDeckPage)
        [_deck tick:seconds
               speed:_platterSpeed
            fraction:player.track && duration > 0 ? position / duration : -1];
    if (!_flipped && _page == kMeterPage) {
        float left, right;
        [player.engine levels:&left right:&right];
        [_meters tick:seconds left:left right:right];
    }
    if (_frame % kFramesPerTextUpdate == 0) [self fitVolumeSlider];
    if (_frame % kFramesPerTextUpdate == 0 && !_scrubber.dragging) {
        _scrubber.value = duration > 0 ? position / duration : 0;
        [self showTime:position of:duration];
    }
    [self tiltKnobLight:seconds];
}

// The light on the volume knob moves when you tilt the phone.
- (void)tiltKnobLight:(double)seconds {
    CMAcceleration gravity = _motion.accelerometerData.acceleration;
    double target = _motion.accelerometerData ? (gravity.x * 1.9 + gravity.y * 0.8) : 0.35;
    // The sensor is never still. Without this limit, iOS would draw the screen again all the time.
    const double visibleChange = 0.02;
    if (fabs(target - _tilt) < visibleChange) return;
    _tilt += (target - _tilt) * MIN(1, seconds * 10);
    NOANIM(_knobLight.layer.transform = CATransform3DMakeRotation(_tilt, 0, 0, 1));
}

- (void)showTime:(double)position of:(double)duration {
    NSString *elapsed = TAClock(position);
    NSString *remaining =
        duration > 0 ? [@"-" stringByAppendingString:TAClock(MAX(0, duration - position))] : @"";
    // Set a label only when its text changes, because each change draws it again.
    if (![_elapsed.text isEqualToString:elapsed]) _elapsed.text = elapsed;
    if (![_remaining.text isEqualToString:remaining]) _remaining.text = remaining;
}

#pragma mark - player state

- (void)update {
    TAPlayer *player = [TAPlayer shared];
    TATrack *track = player.track;
    if (!track) {
        if (self.navigationController.topViewController == self) [self close];
        return;
    }
    NSString *artist;
    _titleLine.text = TAShown(track, &artist);
    _artistLine.text = artist;
    [_playButton setImage:Picture(player.playing ? @"t-pause" : @"t-play")
                 forState:UIControlStateNormal];
    [_playButton setImage:Picture(player.playing ? @"t-pause-down" : @"t-play-down")
                 forState:UIControlStateHighlighted];
    _playButton.accessibilityLabel = player.playing ? Tr(@"Pause") : Tr(@"Play");
    if (player.waiting && player.playing)
        [_spinner startAnimating];
    else
        [_spinner stopAnimating];
    if (![_videoId isEqualToString:track.vid]) {
        _videoId = track.vid;
        _lyrics.videoId = track.vid;
        [self loadArtwork:track];
        if (!_lyrics.hidden) [_lyrics load];
    }
    if (_flipped) [_queue reload];
}

- (void)loadArtwork:(TATrack *)track {
    [_cover setTrack:track size:TACoverLarge];
    [_deck setCover:nil];
    _thumb.image = _reflection.image = nil;
    __weak TANowVC *me = self;
    [TACovers load:track
              size:TACoverLarge
              done:^(UIImage *large) {
                  TANowVC *screen = me;
                  if (!screen || ![screen->_videoId isEqualToString:track.vid]) return;
                  if (large) {
                      [screen showArtwork:large];
                      return;
                  }
                  // There is no large cover: use the small one.
                  [TACovers load:track
                            size:TACoverSmall
                            done:^(UIImage *small) {
                                if ([screen->_videoId isEqualToString:track.vid])
                                    [screen showArtwork:small];
                            }];
              }];
}

// The lower part of the cover, upside down, that becomes black.
static UIImage *ReflectionImage(UIImage *cover, CGSize size) {
    return TARenderImage(size, YES, ^{
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSaveGState(context);
        CGContextTranslateCTM(context, 0, kCoverSize);
        CGContextScaleCTM(context, 1, -1);
        [cover drawInRect:CGRectMake(0, 0, kCoverSize, kCoverSize)];
        CGContextRestoreGState(context);
        NSArray *colors =
            @[ (id)[UIColor colorWithWhite:0 alpha:0.6].CGColor, (id)[UIColor blackColor].CGColor ];
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient =
            CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
        CGContextDrawLinearGradient(context, gradient, CGPointZero, CGPointMake(0, size.height), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
    });
}

static UIImage *ThumbImage(UIImage *cover) {
    CGSize size = CGSizeMake(26, 26);
    return TARenderImage(size, YES, ^{
        CGContextSetInterpolationQuality(UIGraphicsGetCurrentContext(), kCGInterpolationHigh);
        [cover drawInRect:CGRectMake(0, 0, size.width, size.height)];
    });
}

// The record label, the small picture on the flip key and the reflection.
- (void)showArtwork:(UIImage *)image {
    [_deck setCover:image];
    if (!image) return;
    NSString *videoId = _videoId;
    CGSize reflectionSize = _reflection.bounds.size; // zero without a reflection
    TABackground(^{
        UIImage *thumb = ThumbImage(image);
        UIImage *reflection = reflectionSize.height ? ReflectionImage(image, reflectionSize) : nil;
        TAMain(^{
            if (![_videoId isEqualToString:videoId]) return; // the next song plays already
            _thumb.image = thumb;
            _reflection.image = reflection;
        });
    });
}

#pragma mark - volume

- (void)volume {
    TASetVolume(_volumeSlider.value);
}

- (void)volumeMoved {
    if (!_volumeSlider.dragging) _volumeSlider.value = TAVolumeNow();
}

// The volume slider becomes shorter when the AirPlay key appears. iOS gives no event for this, so
// tick: looks at the buttons of the volume view.
- (void)fitVolumeSlider {
    BOOL routeKeyShows = NO;
    for (UIView *view in _routeView.subviews)
        if ([view isKindOfClass:[UIButton class]] && !view.hidden && view.alpha > 0.01)
            routeKeyShows = YES;
    CGFloat width = routeKeyShows ? kVolumeWidthWithRoute : kVolumeWidth;
    if (_volumeSlider.dragging || _volumeSlider.bounds.size.width == width) return;
    [UIView animateWithDuration:self.view.window ? 0.25 : 0
                     animations:^{
                         _volumeSlider.frame = CGRectMake(32, 58, width, 30);
                         [_volumeSlider placeParts];
                     }];
}

#pragma mark - actions

- (void)close {
    [self.navigationController popViewControllerAnimated:YES];
}

// From the turntable: the record slows down as on a real one.
- (void)toggleVinyl {
    TAPlayer *player = [TAPlayer shared];
    player.engine.vinyl = YES;
    [player toggle];
}

// From the play key: the slow stop only when you see the turntable and want it.
- (void)toggle {
    TAPlayer *player = [TAPlayer shared];
    player.engine.vinyl = _page == kDeckPage && TAPref(@"vinylStop");
    [player toggle];
}

- (void)prev {
    [[TAPlayer shared] back];
}

- (void)next {
    [[TAPlayer shared] forward];
}

// While you drag: show the time only. Seek when you let go.
- (void)scrubbing {
    TAPlayer *player = [TAPlayer shared];
    [self showTime:_scrubber.value * player.duration of:player.duration];
}

- (void)scrubbed {
    TAPlayer *player = [TAPlayer shared];
    [player seek:_scrubber.value * player.duration];
}

- (void)tapArt:(UITapGestureRecognizer *)gesture {
    if (!_lyrics.hidden && _page == kCoverPage) {
        [self showLyrics:NO];
        return;
    }
    if (_page == kDeckPage && [_deck isOnRecord:[gesture locationInView:_deck]]) {
        [self toggleVinyl];
        return;
    }
    [self showSongMenu];
}

- (void)showSongMenu {
    TATrack *track = [TAPlayer shared].track;
    if (!track) return;
    TALibrary *library = [TALibrary shared];
    BOOL saved = [library track:track.vid].inLibrary;
    NSMutableArray *titles = [NSMutableArray array], *actions = [NSMutableArray array];
    void (^add)(NSString *, dispatch_block_t) = ^(NSString *title, dispatch_block_t action) {
        [titles addObject:title];
        [actions addObject:[action copy]];
    };
    if (!saved)
        add(Tr(@"Add to Songs"), ^{
            [library add:@[ track ]];
            [TAToast show:Tr(@"Added to your songs")];
        });
    add(Tr(@"Add to Mixtape…"), ^{ TAAddToMixtape(@[ track ], self); });
    add(Tr(@"Lyrics"), ^{
        if (_page) [self showPage:kCoverPage];
        [self showLyrics:YES];
    });
    add(Tr(@"Start Radio"), ^{
        [[TAPlayer shared] radioFromHere];
        [TAToast show:Tr(@"Songs like this one play next")];
    });
    ShowChoices(track.title, titles, saved ? Tr(@"Delete Song") : nil, self.view, ^(NSInteger i) {
        if (i < 0)
            [library remove:track];
        else if (i < (NSInteger)actions.count)
            ((dispatch_block_t)actions[i])();
    });
}

- (void)showLyrics:(BOOL)on {
    _lyrics.hidden = !on;
    if (on) [_lyrics load];
}

#pragma mark - pages

- (void)showPage:(int)page {
    _page = page;
    _pages.contentOffset = CGPointMake(page * 320, 0);
    [self paged];
}

// The page dots show while you swipe, then go away.
- (void)paged {
    for (int i = 0; i < kPageCount; i++)
        [(UIImageView *)_dots.subviews[i] setHighlighted:i == _page];
    _dots.alpha = 1;
    [[NSUserDefaults standardUserDefaults] setInteger:_page forKey:@"nowPage"];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideDots) object:nil];
    [self performSelector:@selector(hideDots) withObject:nil afterDelay:kDotsTime];
}

- (void)hideDots {
    [UIView animateWithDuration:0.4 animations:^{ _dots.alpha = 0; }];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView != _pages) return;
    int page = (int)lroundf(scrollView.contentOffset.x / 320);
    if (page != _page && page >= 0 && page < kPageCount) {
        _page = page;
        [self paged];
    }
}

#pragma mark - the queue on the back

- (void)flip {
    [self showQueue:!_flipped];
}

- (void)showQueue:(BOOL)on {
    [self showQueue:on animated:YES];
}

// Turn the art over, and the flip key with it. On the back, the key shows the cover.
- (void)showQueue:(BOOL)on animated:(BOOL)animated {
    if (on == _flipped) return;
    _flipped = on;
    if (!_queue) _queue = [[TAQueue alloc] initWithFrame:_art.bounds];
    if (on) [_queue reload];
    [self turn:_art
          toBack:on
        animated:animated
         changes:^{
             [on ? _front : _queue removeFromSuperview];
             [_art addSubview:on ? _queue : _front];
             if (on) [_queue showCurrent];
         }];
    [self turn:_flipButton
          toBack:on
        animated:animated
         changes:^{
             _thumb.hidden = !on;
             [_flipButton setImage:on ? nil : Picture(@"n-list") forState:UIControlStateNormal];
         }];
}

- (void)turn:(UIView *)view
      toBack:(BOOL)toBack
    animated:(BOOL)animated
     changes:(dispatch_block_t)changes {
    [UIView transitionWithView:view
                      duration:animated ? 0.65 : 0
                       options:toBack ? UIViewAnimationOptionTransitionFlipFromRight
                                      : UIViewAnimationOptionTransitionFlipFromLeft
                    animations:changes
                    completion:nil];
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}
@end
