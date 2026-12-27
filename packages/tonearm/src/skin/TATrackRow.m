// The song row: cover or number, title, artist, time, add button and download progress.
#import "TASkin.h"

static const CGFloat kCoverWidth = 50;
static const CGFloat kCoverHeight = 49;    // the row without its separator line
static const CGFloat kAccessoryWidth = 46; // the add button
static const CGFloat kNumberWidth = 38;    // the number column of the compact row

// A small pie chart that shows the download progress.
@interface TAPie : UIView
@property (nonatomic) float value; // 0…1
@end

@implementation TAPie
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.opaque = NO;
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
    }
    return self;
}

- (void)setValue:(float)value {
    if (fabsf(value - _value) < 0.005) return; // too small to see: do not draw again
    _value = value;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect circle = CGRectInset(self.bounds, 2, 2);
    CGFloat radius = circle.size.width / 2;
    CGPoint centre = CGPointMake(CGRectGetMidX(circle), CGRectGetMidY(circle));
    // White rim with a shadow, grey disc, then the amber slice from 12 o'clock.
    CGContextSetShadowWithColor(context, CGSizeMake(0, 1), 1.5,
                                [UIColor colorWithWhite:0 alpha:0.45].CGColor);
    [[UIColor whiteColor] setFill];
    CGContextFillEllipseInRect(context, circle);
    CGContextSetShadowWithColor(context, CGSizeZero, 0, NULL);
    [RGBColor(0xc2c4c8) setFill];
    CGContextFillEllipseInRect(context, CGRectInset(circle, 1.5, 1.5));
    [RGBColor(0xf39a1b) setFill];
    CGContextMoveToPoint(context, centre.x, centre.y);
    // Show at least 2 %, so that a new download is visible.
    CGContextAddArc(context, centre.x, centre.y, radius - 1.5, -M_PI_2,
                    -M_PI_2 + 2 * M_PI * MAX(0.02, _value), 0);
    CGContextFillPath(context);
}
@end

// Draws all texts of the row, and the line below it, into one opaque picture. Separate labels are
// too slow here: iOS must draw and blend each one, and fast scrolling needs a new row in each
// frame.
@interface TATrackText : UIView
@property (nonatomic, copy) NSString *title, *subtitle, *number, *duration;
@property (nonatomic) BOOL compact, selected;
@property (nonatomic) CGFloat textLeft, textRight;
@end

@implementation TATrackText

- (void)setSelected:(BOOL)selected {
    if (selected == _selected) return;
    _selected = selected;
    [self updateBackground];
}

// A selected row shows the amber picture behind the text.
- (void)updateBackground {
    self.opaque = !_selected;
    self.backgroundColor = _selected ? [UIColor clearColor] : TASilver;
    [self setNeedsDisplay];
}

- (void)drawText:(NSString *)text
            rect:(CGRect)rect
            font:(UIFont *)font
           color:(UIColor *)color
       alignment:(NSTextAlignment)alignment {
    if (!text.length) return;
    rect.origin.y += roundf((rect.size.height - font.lineHeight) / 2); // the middle, as in a label
    rect.size.height = font.lineHeight + 4; // room for the lower part of letters such as "g"
    UIColor *amberShadow = [UIColor colorWithRed:0.6 green:0.3 blue:0 alpha:0.5];
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetShadowWithColor(context, CGSizeMake(0, 1), 0,
                                (_selected ? amberShadow : TALift).CGColor);
    [_selected ? [UIColor whiteColor] : color set];
    [text drawInRect:rect
             withFont:font
        lineBreakMode:NSLineBreakByTruncatingTail
            alignment:alignment];
}

- (void)drawRect:(CGRect)rect {
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height - 1;
    if (_compact) {
        CGFloat durationLeft = _textRight - 46;
        CGFloat titleRight = _duration ? _textRight - 50 : _textRight;
        [self drawText:_number
                  rect:CGRectMake(0, 0, kNumberWidth, height)
                  font:TABold(13)
                 color:TAInk2
             alignment:NSTextAlignmentCenter];
        [self drawText:_title
                  rect:CGRectMake(_textLeft, 0, titleRight - _textLeft, height)
                  font:TABold(15)
                 color:TAInk
             alignment:NSTextAlignmentLeft];
        [self drawText:_duration
                  rect:CGRectMake(durationLeft, 0, 46, height)
                  font:TAFont(13)
                 color:TAInk2
             alignment:NSTextAlignmentRight];
    } else {
        [self drawText:_title
                  rect:CGRectMake(_textLeft, 5, _textRight - _textLeft, 22)
                  font:TABold(17)
                 color:TAInk
             alignment:NSTextAlignmentLeft];
        [self drawText:_subtitle
                  rect:CGRectMake(_textLeft, 26, _textRight - _textLeft, 17)
                  font:TAFont(13)
                 color:TAInk2
             alignment:NSTextAlignmentLeft];
    }
    CGContextSetShadowWithColor(UIGraphicsGetCurrentContext(), CGSizeZero, 0, NULL);
    [RGBColor(0xc6c7c9) setFill];
    if (_compact) UIRectFill(CGRectMake(kNumberWidth, 0, 0.5, height));
    UIRectFill(CGRectMake(0, height, width, 0.5));
    [TALift setFill];
    UIRectFill(CGRectMake(0, height + 0.5, width, 0.5));
}
@end

@implementation TATrackRow {
    TATrackText *_text;
    TACoverView *_cover;
    // These parts are rare. The row makes them when it needs them for the first time.
    UIImageView *_playingMark;
    UIView *_coverShade;
    UIButton *_accessory;
    TAPie *_pie;
    BOOL _hasAccessory;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier])) {
        _text = [[TATrackText alloc] initWithFrame:CGRectZero];
        _text.contentMode = UIViewContentModeRedraw;
        [_text updateBackground];
        [self.contentView addSubview:_text];
        _cover = [[TACoverView alloc] initWithFrame:CGRectMake(0, 0, kCoverWidth, kCoverHeight)];
        [self.contentView addSubview:_cover];
        [self addGestureRecognizer:[[UILongPressGestureRecognizer alloc]
                                       initWithTarget:self
                                               action:@selector(held:)]];
        self.noLine = YES; // the text view draws it
    }
    return self;
}

- (void)prepareLabels {
}

- (NSArray *)engravedLabels {
    return @[];
}

- (void)tint {
    [super tint];
    _text.selected = self.highlighted || self.selected;
}

- (UIView *)coverShade {
    if (!_coverShade) {
        _coverShade = [[UIView alloc] initWithFrame:_cover.frame];
        _coverShade.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        [self.contentView insertSubview:_coverShade aboveSubview:_cover];
    }
    return _coverShade;
}

- (UIImageView *)playingMark {
    if (!_playingMark) {
        _playingMark = [[UIImageView alloc] initWithImage:Picture(@"playing")];
        [self.contentView addSubview:_playingMark];
    }
    return _playingMark;
}

- (UIButton *)accessory {
    if (!_accessory) {
        _accessory = [UIButton buttonWithType:UIButtonTypeCustom];
        [_accessory addTarget:self
                       action:@selector(accessoryTapped)
             forControlEvents:UIControlEventTouchUpInside];
        _accessory.exclusiveTouch = YES;
        [self.contentView insertSubview:_accessory aboveSubview:_text];
    }
    return _accessory;
}

- (TAPie *)pie {
    if (!_pie) {
        _pie = [[TAPie alloc] initWithFrame:CGRectMake(0, 0, 22, 22)];
        [self.contentView addSubview:_pie];
    }
    return _pie;
}

- (void)held:(UIGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan && _onHold && !self.editing) _onHold(_track);
}

- (void)setTrack:(TATrack *)track accessory:(BOOL)accessory {
    _track = track;
    _hasAccessory = accessory;
    NSString *artist;
    NSString *title = TAShown(track, &artist);
    _text.title = _compact ? track.title : title; // the album page shows the full title
    _text.subtitle = artist;
    _text.duration = track.duration && !accessory ? TAClock(track.duration) : nil;
    _text.compact = _compact;
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", title, artist];
    _cover.hidden = _compact;
    if (!_compact) [_cover setTrack:track size:TACoverSmall];
    [self refresh];
    [_text setNeedsDisplay];
    [self setNeedsLayout];
}

// Updates the parts that change while the row is visible.
- (void)refresh {
    TATrack *track = [[TALibrary shared] track:_track.vid] ?: _track;
    BOOL playing = [[TAPlayer shared].track.vid isEqualToString:track.vid];
    if (playing) [self playingMark];
    _playingMark.hidden = !playing;
    if (playing && !_compact) [self coverShade];
    _coverShade.hidden = !playing || _compact;

    BOOL showsNumber = _compact && !playing && track.number;
    NSString *number = showsNumber ? [NSString stringWithFormat:@"%d", track.number] : nil;
    if (number != _text.number && ![number isEqualToString:_text.number]) {
        _text.number = number;
        [_text setNeedsDisplay];
    }

    float progress = _hasAccessory ? [[TADownloads shared] progress:track] : -1;
    if (progress >= 0) self.pie.value = progress;
    _pie.hidden = progress < 0;
    if (_hasAccessory) {
        // During a download, the pie replaces the button picture.
        UIImage *picture =
            progress >= 0 ? nil : Picture(track.inLibrary ? @"acc-have" : @"acc-add");
        [self.accessory setImage:picture forState:UIControlStateNormal];
        _accessory.accessibilityLabel = track.inLibrary ? Tr(@"In your songs") : Tr(@"Add");
    }
    _accessory.hidden = !_hasAccessory;
}

// Cancel a download, add the song, or open the menu of a song that is already in the library.
- (void)accessoryTapped {
    TALibrary *library = [TALibrary shared];
    TATrack *track = [library intern:_track];
    if ([[TADownloads shared] progress:track] >= 0)
        [[TADownloads shared] cancel:track];
    else if (!track.inLibrary) {
        [library add:@[ track ]];
        _accessory.transform = CGAffineTransformMakeScale(1.5, 1.5); // a short "pop"
        [UIView animateWithDuration:0.3
                         animations:^{ _accessory.transform = CGAffineTransformIdentity; }];
    } else if (_onHold)
        _onHold(track);
    [self refresh];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    CGFloat indent = self.editing && !_compact ? 6 : 0;
    _cover.frame = CGRectMake(indent, 0, kCoverWidth, kCoverHeight);
    _coverShade.frame = _cover.frame;
    _playingMark.center = _compact ? CGPointMake(19, 22) : CGPointMake(25 + indent, 25);
    _accessory.frame =
        CGRectMake(size.width - kAccessoryWidth, 0, kAccessoryWidth, size.height - 1);
    _pie.center = CGPointMake(size.width - 23, roundf((size.height - 1) / 2));
    _text.textLeft = _compact ? 48 : 60 + indent;
    _text.textRight = size.width - (_hasAccessory ? kAccessoryWidth : 10);
    // Beside an index, the content view is narrower than the row. The line has the full width.
    _text.frame = CGRectMake(0, 0, self.bounds.size.width, size.height);
}
@end
