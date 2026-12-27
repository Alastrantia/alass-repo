// The turntable page of the player. The iPhone 4 has many pixels and a small GPU: all parts that
// stand still, or that turn together, are drawn into one picture.
#import "TADeck.h"
#import "TAPlayer.h"
#import "TANoAnimation.h"

// Geometry in points, on a board of 320 x 320 in the middle of the view. The distance of the needle
// from the centre of the record gives the position in the song.
static const CGFloat kRecordX = 136, kRecordY = 162; // centre of the record
static const CGFloat kPivotX = 281, kPivotY = 62;    // pivot of the arm
static const CGFloat kArmLength = 170;
static const CGFloat kOuterRadius = 113, kInnerRadius = 52; // start and end of the song
static const CGFloat kRestRadius = 134;                     // the needle is off the record
static const CGFloat kDragOuterRadius = 132;                // you cannot drag the arm farther out
static const CGFloat kDiscSize = 254;                       // platter and record
static const CGFloat kBoardSize = 320;

// Rotation of the arm (it hangs down at 0) that puts the needle at this distance from the centre.
static double ArmAngle(double radius) {
    double d = hypot(kRecordX - kPivotX, kRecordY - kPivotY);
    double base = atan2(kRecordY - kPivotY, kRecordX - kPivotX);
    double cosine = (d * d + kArmLength * kArmLength - radius * radius) / (2 * d * kArmLength);
    return base - acos(MAX(-1, MIN(1, cosine))) - M_PI_2;
}

// The opposite of ArmAngle.
static double NeedleRadius(double angle) {
    double base = atan2(kRecordY - kPivotY, kRecordX - kPivotX);
    double d = hypot(kRecordX - kPivotX, kRecordY - kPivotY);
    return sqrt(d * d + kArmLength * kArmLength - 2 * d * kArmLength * cos(base - M_PI_2 - angle));
}

static CALayer *AddImageLayer(CALayer *parent, NSString *name, CGPoint position) {
    CALayer *layer = [CALayer layer];
    UIImage *image = Picture(name);
    layer.contents = (__bridge id)image.CGImage;
    layer.bounds = CGRectMake(0, 0, image.size.width, image.size.height);
    layer.position = position;
    [parent addSublayer:layer];
    return layer;
}

static void DrawCentred(NSString *name, CGFloat x, CGFloat y) {
    UIImage *image = LoadPicture(name);
    [image drawAtPoint:CGPointMake(x - image.size.width / 2, y - image.size.height / 2)];
}

UIImage *TARenderImage(CGSize size, BOOL opaque, dispatch_block_t draw) {
    UIGraphicsBeginImageContextWithOptions(size, opaque, 2);
    draw();
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

// The pictures of the turntable that do not change. An iPhone 4 needs 0.6 s to draw them, so the
// app draws them in the background before you open the player.
@interface TADeckPictures : NSObject
@property (nonatomic, readonly) UIImage *plinth; // all that stands still behind the record
@property (nonatomic, readonly) UIImage *disc;   // platter and record, without a label
@property (nonatomic, readonly) UIImage *light;  // on platter and record; it does not turn
@end

@implementation TADeckPictures

// If a different thread draws them at this moment, this function waits for it.
+ (instancetype)shared {
    static TADeckPictures *pictures;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ pictures = [self new]; });
    return pictures;
}

- (instancetype)init {
    if ((self = [super init])) {
        CGSize size = CGSizeMake(320, TADeckHeight());
        CGFloat boardY = (size.height - kBoardSize) / 2;
        _plinth = TARenderImage(size, YES, ^{
            [LoadPicture(@"plinth") drawAtPoint:CGPointZero];
            DrawCentred(@"platter-shadow", kRecordX, boardY + kRecordY);
            DrawCentred(@"armbase", kPivotX, boardY + kPivotY);
        });
        _disc = TARenderImage(CGSizeMake(kDiscSize, kDiscSize), NO, ^{
            DrawCentred(@"platter", kDiscSize / 2, kDiscSize / 2);
            DrawCentred(@"record", kDiscSize / 2, kDiscSize / 2);
        });
        _light = [self lightImage];
    }
    return self;
}

- (UIImage *)lightImage {
    return TARenderImage(CGSizeMake(kDiscSize, kDiscSize), NO, ^{
        DrawCentred(@"platter-light", kDiscSize / 2, kDiscSize / 2);
        CGFloat radius = LoadPicture(@"record").size.width / 2;
        CGContextRef context = UIGraphicsGetCurrentContext();
        // Cut the record out of the platter light: the record has its own light.
        CGContextSetBlendMode(context, kCGBlendModeClear);
        CGContextFillEllipseInRect(
            context,
            CGRectMake(kDiscSize / 2 - radius, kDiscSize / 2 - radius, 2 * radius, 2 * radius));
        CGContextSetBlendMode(context, kCGBlendModeNormal);
        DrawCentred(@"record-light", kDiscSize / 2, kDiscSize / 2);
        DrawCentred(@"label-light", kDiscSize / 2, kDiscSize / 2);
    });
}
@end

// The disc with the cover as its label.
static UIImage *DiscImage(UIImage *cover) {
    return TARenderImage(CGSizeMake(kDiscSize, kDiscSize), NO, ^{
        [[TADeckPictures shared].disc drawAtPoint:CGPointZero];
        CGRect label = CGRectMake(kDiscSize / 2 - 44, kDiscSize / 2 - 44, 88, 88);
        [[UIBezierPath bezierPathWithOvalInRect:label] addClip];
        [(cover ?: Picture(@"nocover")) drawInRect:label];
    });
}

@implementation TADeck {
    UIView *_board; // has all moving parts
    CALayer *_disc, *_arm, *_armShadow;
    int _coverGeneration; // only the newest cover is used
    UIButton *_key33, *_key45;
    double _rotation, _armAngle, _dragAngle;
    BOOL _dragging;
    UIView *_grab; // an invisible view that follows the head of the arm
}

+ (void)preparePictures {
    [TADeckPictures shared];
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.clipsToBounds = YES;
        [self buildLayers];
        CGFloat keyY = frame.size.height - 52;
        _key33 = TAIcon(@"rpm33", nil, CGRectMake(240, keyY, 34, 30), self, @selector(rpm:));
        _key45 = TAIcon(@"rpm45", nil, CGRectMake(278, keyY, 34, 30), self, @selector(rpm:));
        _key33.showsTouchWhenHighlighted = _key45.showsTouchWhenHighlighted = NO;
        [self addSubview:_key33];
        [self addSubview:_key45];
        [self updateSpeedKeys];
        _grab = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 76, 90)];
        [_grab
            addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                         action:@selector(pan:)]];
        [_board addSubview:_grab];
        _armAngle = ArmAngle(kRestRadius);
    }
    return self;
}

// From back to front: the plinth, the disc, the light, the shadow of the arm, the arm, its cap.
- (void)buildLayers {
    TADeckPictures *pictures = [TADeckPictures shared];
    CGFloat boardY = (self.bounds.size.height - kBoardSize) / 2;
    [self addSubview:[[UIImageView alloc] initWithImage:pictures.plinth]];
    _board = [[UIView alloc] initWithFrame:CGRectMake(0, boardY, kBoardSize, kBoardSize)];
    [self addSubview:_board];
    CALayer *root = _board.layer;
    CGPoint centre = CGPointMake(kRecordX, kRecordY);
    CGPoint pivot = CGPointMake(kPivotX, kPivotY);
    CALayer * (^addDiscLayer)(UIImage *) = ^(UIImage *image) {
        CALayer *layer = [CALayer layer];
        layer.bounds = CGRectMake(0, 0, kDiscSize, kDiscSize);
        layer.position = centre;
        layer.contents = (__bridge id)image.CGImage;
        [root addSublayer:layer];
        return layer;
    };
    _disc = addDiscLayer(pictures.disc);
    addDiscLayer(pictures.light);
    _armShadow = AddImageLayer(root, @"tonearm-shadow", CGPointMake(kPivotX + 5, kPivotY + 7));
    _arm = AddImageLayer(root, @"tonearm", pivot);
    // The arm turns about its pivot, which is 92 points from the top of the 480 point image.
    CGPoint anchor = CGPointMake(0.5, 92.0 / 480);
    _arm.anchorPoint = _armShadow.anchorPoint = anchor;
    AddImageLayer(root, @"armcap", pivot);
}

- (void)rpm:(UIButton *)key {
    [TAPlayer shared].engine.speed = key == _key45 ? 1.35f : 1; // 45 / 33⅓
    [self updateSpeedKeys];
}

- (void)updateSpeedKeys {
    BOOL fast = [TAPlayer shared].engine.speed > 1.1;
    [_key33 setImage:Picture(fast ? @"rpm33" : @"rpm33-on") forState:UIControlStateNormal];
    [_key45 setImage:Picture(fast ? @"rpm45-on" : @"rpm45") forState:UIControlStateNormal];
}

// Drawing the disc takes time, so do it in the background.
- (void)setCover:(UIImage *)cover {
    int generation = ++_coverGeneration;
    TABackground(^{
        UIImage *disc = DiscImage(cover);
        TAMain(^{
            if (generation == _coverGeneration) NOANIM(_disc.contents = (__bridge id)disc.CGImage);
        });
    });
}

- (BOOL)isOnRecord:(CGPoint)pointInDeck {
    CGPoint point = [self convertPoint:pointInDeck toView:_board];
    return hypot(point.x - kRecordX, point.y - kRecordY) < 125;
}

// Drag the arm. Put it down on the record to seek, or off the record to stop.
- (void)pan:(UIPanGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) _dragging = YES;
    CGPoint point = [gesture locationInView:_board];
    double angle = atan2(point.y - kPivotY, point.x - kPivotX) - M_PI_2 - 0.02;
    double lowest = ArmAngle(kDragOuterRadius), highest = ArmAngle(kInnerRadius);
    _dragAngle = MAX(lowest, MIN(highest, angle));
    if (gesture.state == UIGestureRecognizerStateEnded ||
        gesture.state == UIGestureRecognizerStateCancelled) {
        _dragging = NO;
        double radius = NeedleRadius(_dragAngle);
        if (radius > kOuterRadius + 8) {
            if ([TAPlayer shared].playing && _onToggle) _onToggle();
        } else if (_onSeek)
            _onSeek(MAX(0, MIN(1, (kOuterRadius - radius) / (kOuterRadius - kInnerRadius))));
    }
}

- (void)tick:(double)seconds speed:(float)speed fraction:(double)fraction {
    // 33⅓ turns per minute are 200 degrees per second.
    _rotation = fmod(_rotation + seconds * speed * 200 * M_PI / 180, 2 * M_PI);
    double target = _dragging ? _dragAngle
                    : fraction < 0
                        ? ArmAngle(kRestRadius)
                        : ArmAngle(kOuterRadius - (kOuterRadius - kInnerRadius) * fraction);
    // The arm moves smoothly to its target, and faster under the finger.
    _armAngle += (target - _armAngle) * MIN(1, seconds * (_dragging ? 30 : 7));
    CATransform3D discTransform = CATransform3DMakeRotation(_rotation, 0, 0, 1);
    CATransform3D armTransform = CATransform3DMakeRotation(_armAngle, 0, 0, 1);
    BOOL lifted = _dragging || fabs(target - _armAngle) > 0.02;
    NOANIM({
        _disc.transform = discTransform;
        _arm.transform = armTransform;
        _armShadow.transform = armTransform;
        // A lifted arm throws its shadow farther.
        _armShadow.position = CGPointMake(kPivotX + (lifted ? 9 : 5), kPivotY + (lifted ? 13 : 7));
    });
    double headAngle = _armAngle + M_PI_2;
    _grab.center = CGPointMake(kPivotX + cos(headAngle) * (kArmLength - 20),
                               kPivotY + sin(headAngle) * (kArmLength - 20));
}
@end
