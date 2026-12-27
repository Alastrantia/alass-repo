// Cover Flow, as on the iPod: turn the phone, move through the shelf, and tap a cover to see the
// songs on its back.
#import "TAScreens.h"

static const CGFloat kSide = 172;            // a cover
static const CGFloat kReflectionHeight = 96; // below each cover
static const CGFloat kGap = 46;              // between two covers at the side
static const CGFloat kNear = 98;             // from the centre cover to the first one at the side
static const CGFloat kBackWidth = 270, kBackHeight = 236; // the back of a cover, with the songs
static const CGFloat kPerspective = -1 / 520.0;

@interface TACoverFlowVC () <UIScrollViewDelegate, UITableViewDataSource, UITableViewDelegate>
@end

@implementation TACoverFlowVC {
    UIScrollView *_scrollView; // empty: it only gives the position of the flow
    UIView *_stage, *_back;    // the layers of the covers; the back of the open cover
    NSArray *_albums;
    NSMutableDictionary *_visibleLayers; // index -> layer
    NSMutableArray *_spareLayers;        // layers to use again
    UILabel *_artistLabel, *_titleLabel;
    NSInteger _current, _open; // _open is -1 when no cover is turned
    UITableView *_trackList;
    UIButton *_playButton;
    CGFloat _width, _height;
}

- (BOOL)prefersStatusBarHidden {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskLandscape;
}

- (BOOL)shouldAutorotate {
    return YES;
}

- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation {
    return [UIDevice currentDevice].orientation == UIDeviceOrientationLandscapeRight
               ? UIInterfaceOrientationLandscapeLeft
               : UIInterfaceOrientationLandscapeRight;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    _albums = [TALibrary shared].albums;
    _visibleLayers = [NSMutableDictionary dictionary];
    _spareLayers = [NSMutableArray array];
    _open = -1;
    _current = -1;
}

// iOS 6 hides the status bar with this property. It does not ask prefersStatusBarHidden.
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [UIApplication sharedApplication].statusBarHidden = YES;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [UIApplication sharedApplication].statusBarHidden = NO;
}

// Build the screen here, because the size is correct only after the turn to landscape.
- (void)viewDidLayoutSubviews {
    CGSize size = self.view.bounds.size;
    if (_width == size.width || size.width < size.height) return;
    for (UIView *view in [self.view.subviews copy])
        [view removeFromSuperview];
    [_visibleLayers removeAllObjects];
    [_spareLayers removeAllObjects];
    _width = size.width;
    _height = size.height;
    [self buildViews];
    [self playerStateChanged];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(playerStateChanged)
                                                 name:TAPlayerChanged
                                               object:nil];
    if (!_albums.count) {
        _artistLabel.text = Tr(@"No Covers Yet");
        _titleLabel.text = Tr(@"Songs you add show up here.");
    }
    _scrollView.contentOffset = CGPointMake([self startIndex] * kGap, 0);
    [self layoutCovers];
}

- (void)buildViews {
    _stage = [[UIView alloc] initWithFrame:CGRectMake(0, 0, _width, _height)];
    CATransform3D perspective = CATransform3DIdentity;
    perspective.m34 = kPerspective;
    _stage.layer.sublayerTransform = perspective;
    _stage.userInteractionEnabled = NO;
    [self.view addSubview:_stage];
    _scrollView = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    _scrollView.contentSize =
        CGSizeMake(_width + MAX(0, (NSInteger)_albums.count - 1) * kGap, _height);
    _scrollView.delegate = self;
    _scrollView.showsHorizontalScrollIndicator = NO;
    _scrollView.decelerationRate = UIScrollViewDecelerationRateFast;
    [self.view addSubview:_scrollView];
    [_scrollView
        addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                     action:@selector(tap:)]];
    _artistLabel = MakeLabel(CGRectMake(70, _height - 52, _width - 140, 20), TABold(15),
                             [UIColor whiteColor], nil, 0);
    _artistLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_artistLabel];
    _titleLabel = MakeLabel(CGRectMake(70, _height - 32, _width - 140, 18), TABold(13),
                            RGBColor(0x9a9da2), nil, 0);
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_titleLabel];
    _playButton =
        TAIcon(@"s-play", nil, CGRectMake(8, _height - 48, 44, 44), self, @selector(toggle));
    [self.view addSubview:_playButton];
}

// The album of the current song. Without a song, start a little way into a long shelf, so that
// there are covers on both sides.
- (NSInteger)startIndex {
    NSInteger start = 0;
    TATrack *playing = [TAPlayer shared].track;
    for (NSUInteger i = 0; i < _albums.count; i++)
        if (playing && [[_albums[i] tracks] containsObject:playing])
            start = i;
        else if (!playing && _albums.count > 6)
            start = 3;
    return start;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)toggle {
    if ([TAPlayer shared].track) [[TAPlayer shared] toggle];
}

- (void)playerStateChanged {
    [_playButton setImage:Picture([TAPlayer shared].playing ? @"s-pause" : @"s-play")
                 forState:UIControlStateNormal];
    _playButton.hidden = ![TAPlayer shared].track;
    [_trackList reloadData];
}

#pragma mark - covers

// The cover and its fading reflection in one opaque picture: one texture for each cover.
static UIImage *Mirror(UIImage *cover) {
    CGFloat side = kSide, height = kReflectionHeight;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side + height), YES, 2);
    CGContextRef context = UIGraphicsGetCurrentContext();
    [[UIColor blackColor] setFill];
    UIRectFill(CGRectMake(0, 0, side, side + height));
    [cover drawInRect:CGRectMake(0, 0, side, side)];
    CGContextSaveGState(context);
    CGContextClipToRect(context, CGRectMake(0, side + 1, side, height));
    CGContextTranslateCTM(context, 0, 2 * side + 1);
    CGContextScaleCTM(context, 1, -1);
    [cover drawInRect:CGRectMake(0, 0, side, side)];
    CGContextRestoreGState(context);
    // A black gradient: the reflection is black again where the titles start.
    CGFloat colours[] = {0, 0, 0, 0.6, 0, 0, 0, 1}, locations[] = {0, 0.7};
    CGColorSpaceRef colourSpace = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gradient =
        CGGradientCreateWithColorComponents(colourSpace, colours, locations, 2);
    CGContextDrawLinearGradient(context, gradient, CGPointMake(0, side),
                                CGPointMake(0, side + height), kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(colourSpace);
    UIImage *picture = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return picture;
}

// The layer of the album at this index. It shows an empty sleeve until the cover is ready.
- (CALayer *)layerFor:(NSInteger)index {
    CALayer *layer = _visibleLayers[@(index)];
    if (layer) return layer;
    layer = _spareLayers.lastObject;
    if (layer)
        [_spareLayers removeLastObject];
    else {
        layer = [CALayer layer];
        layer.bounds = CGRectMake(0, 0, kSide, kSide + kReflectionHeight);
        // The anchor is the centre of the cover, not of the cover with its reflection.
        layer.anchorPoint = CGPointMake(0.5, kSide / 2 / (kSide + kReflectionHeight));
        layer.opaque = YES;
        layer.edgeAntialiasingMask = 15; // all four edges
    }
    static UIImage *blank;
    if (!blank) blank = Mirror(Picture(@"nocover-l"));
    layer.contents = (__bridge id)blank.CGImage;
    _visibleLayers[@(index)] = layer;
    [_stage.layer addSublayer:layer];
    [self loadCover:index into:layer];
    return layer;
}

- (void)loadCover:(NSInteger)index into:(CALayer *)layer {
    TAAlbum *album = _albums[index];
    __weak TACoverFlowVC *me = self;
    [TACovers load:album.cover
               vid:album.firstVid
              size:TACoverLarge
              done:^(UIImage *cover) {
                  if (!cover) return;
                  TABackground(^{
                      UIImage *picture = Mirror(cover);
                      TAMain(^{
                          TACoverFlowVC *screen = me;
                          // The layer can show a different album by now.
                          if (screen && screen->_visibleLayers[@(index)] == layer) {
                              [CATransaction begin];
                              [CATransaction setDisableActions:YES];
                              layer.contents = (__bridge id)picture.CGImage;
                              [CATransaction commit];
                          }
                      });
                  });
              }];
}

// Put each cover at its place for the current scroll position. Only the covers that you can see
// have a layer.
- (void)layoutCovers {
    if (!_albums.count) return;
    CGFloat position = _scrollView.contentOffset.x / kGap; // in covers
    NSInteger count = _albums.count;
    NSInteger centre = MAX(0, MIN(count - 1, (NSInteger)lroundf(position)));
    NSInteger reach = (NSInteger)(_width / 2 / kGap) + 2;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (NSNumber *key in _visibleLayers.allKeys)
        if (labs(key.integerValue - centre) > reach) {
            CALayer *layer = _visibleLayers[key];
            [layer removeFromSuperlayer];
            [_visibleLayers removeObjectForKey:key];
            [_spareLayers addObject:layer];
        }
    for (NSInteger i = MAX(0, centre - reach); i <= MIN(count - 1, centre + reach); i++) {
        CALayer *layer = [self layerFor:i];
        // offset: from the centre, in covers. side: -1 to 1, how far the cover is turned.
        CGFloat offset = i - position, side = MAX(-1, MIN(1, offset));
        layer.position =
            CGPointMake(_width / 2 + offset * kGap + side * (kNear - kGap), 24 + kSide / 2);
        layer.zPosition = -fabs(offset) * 2;
        CATransform3D turn = CATransform3DMakeTranslation(0, 0, -fabs(side) * 95);
        layer.transform = CATransform3DRotate(turn, -side * 66 * M_PI / 180, 0, 1, 0);
    }
    [CATransaction commit];
    if (centre != _current) {
        _current = centre;
        TAAlbum *album = _albums[centre];
        _artistLabel.text = album.artist;
        _titleLabel.text = album.title;
    }
}

#pragma mark - touch

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView == _scrollView) [self layoutCovers];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    if (scrollView == _scrollView && _open >= 0) [self close];
}

// Stop with a cover in the centre.
- (void)scrollViewWillEndDragging:(UIScrollView *)scrollView
                     withVelocity:(CGPoint)velocity
              targetContentOffset:(inout CGPoint *)target {
    if (scrollView == _scrollView) target->x = roundf(target->x / kGap) * kGap;
}

// A tap on the centre cover turns it over. A tap at the side moves to that cover.
- (void)tap:(UITapGestureRecognizer *)gesture {
    if (!_albums.count) return;
    if (_open >= 0) {
        [self close];
        return;
    }
    CGFloat x = [gesture locationInView:self.view].x - _width / 2;
    if (fabs(x) < kSide / 2) {
        [self open];
        return;
    }
    NSInteger to = _current + (x > 0 ? 1 : -1) * (1 + (NSInteger)(MAX(0, fabs(x) - kNear) / kGap));
    to = MAX(0, MIN((NSInteger)_albums.count - 1, to));
    [_scrollView setContentOffset:CGPointMake(to * kGap, 0) animated:YES];
}

#pragma mark - the back of a cover

- (void)open {
    _open = _current;
    [self buildBack:_albums[_open]];
    [self turn:YES then:nil];
}

- (void)buildBack:(TAAlbum *)album {
    _back = [[UIView alloc]
        initWithFrame:CGRectMake(roundf(_width / 2 - kBackWidth / 2), 10, kBackWidth, kBackHeight)];
    _back.backgroundColor = [UIColor whiteColor];
    _back.layer.borderColor = RGBColor(0x55585c).CGColor;
    _back.layer.borderWidth = 1;
    UIImageView *header =
        [[UIImageView alloc] initWithImage:StretchedPicture(@"header", 2, 1, 2, 1)];
    header.frame = CGRectMake(0, 0, kBackWidth, 40);
    [_back addSubview:header];
    UILabel *artist = MakeLabel(CGRectMake(10, 3, kBackWidth - 20, 17), TABold(13),
                                [UIColor whiteColor], [UIColor colorWithWhite:0 alpha:0.5], 1);
    artist.text = album.artist;
    [_back addSubview:artist];
    UILabel *title = MakeLabel(CGRectMake(10, 19, kBackWidth - 20, 18), TABold(15),
                               [UIColor whiteColor], [UIColor colorWithWhite:0 alpha:0.5], 1);
    title.text = album.title;
    [_back addSubview:title];
    _trackList =
        [[UITableView alloc] initWithFrame:CGRectMake(0, 40, kBackWidth, kBackHeight - 40)];
    _trackList.rowHeight = 38;
    _trackList.separatorStyle = UITableViewCellSeparatorStyleNone;
    _trackList.dataSource = self;
    _trackList.delegate = self;
    [_back addSubview:_trackList];
    [self.view addSubview:_back];
}

// The turn has two halves. The first side turns until you see its edge. Then the second side turns
// from its edge to the front. The back starts and ends at the size of a cover.
- (void)turn:(BOOL)open then:(dispatch_block_t)done {
    CALayer *front = _visibleLayers[@(_open)], *back = _back.layer;
    CATransform3D perspective = CATransform3DIdentity;
    perspective.m34 = kPerspective;
    CATransform3D frontEdge = CATransform3DMakeRotation(M_PI_2, 0, 1, 0);
    CATransform3D backEdge = CATransform3DScale(CATransform3DRotate(perspective, -M_PI_2, 0, 1, 0),
                                                kSide / kBackWidth, kSide / kBackHeight, 1);
    CALayer *first = open ? front : back, *second = open ? back : front;
    CATransform3D firstTo = open ? frontEdge : backEdge;
    CATransform3D secondFrom = open ? backEdge : frontEdge;
    CATransform3D secondTo = open ? perspective : CATransform3DIdentity;
    if (open) back.transform = backEdge;
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.22];
    [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction
                                                  functionWithName:kCAMediaTimingFunctionEaseIn]];
    [CATransaction setCompletionBlock:^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        second.transform = secondFrom;
        [CATransaction commit];
        [CATransaction begin];
        [CATransaction setCompletionBlock:done];
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"transform"];
        animation.fromValue = [NSValue valueWithCATransform3D:secondFrom];
        animation.toValue = [NSValue valueWithCATransform3D:secondTo];
        animation.duration = 0.26;
        animation.timingFunction =
            [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        second.transform = secondTo;
        [second addAnimation:animation forKey:@"t"];
        [CATransaction commit];
    }];
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"transform"];
    animation.toValue = [NSValue valueWithCATransform3D:firstTo];
    first.transform = firstTo;
    [first addAnimation:animation forKey:@"t"];
    [CATransaction commit];
}

- (void)close {
    UIView *back = _back;
    [self turn:NO then:^{ [back removeFromSuperview]; }];
    _trackList = nil;
    _open = -1;
}

#pragma mark - table of songs

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _open < 0 ? 0 : [_albums[_open] tracks].count;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    TATrackRow *row = [table dequeueReusableCellWithIdentifier:@"n"];
    if (!row) {
        row = [[TATrackRow alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"n"];
        row.compact = YES;
        row.noLine = YES;
    }
    TATrack *track = [[_albums[_open] tracks][path.row] copy];
    if (!track.number) track.number = (int)path.row + 1;
    [row setTrack:track accessory:NO];
    return row;
}

- (void)tableView:(UITableView *)table
      willDisplayCell:(UITableViewCell *)cell
    forRowAtIndexPath:(NSIndexPath *)path {
    cell.backgroundColor = path.row % 2 ? [UIColor whiteColor] : RGBColor(0xf0f1f3);
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    TAAlbum *album = _albums[_open];
    [[TAPlayer shared] play:album.tracks from:path.row source:album.sourceName];
}
@end
