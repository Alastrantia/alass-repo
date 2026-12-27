#import "PRLInputBar.h"
#import "PRLCore.h"
#import "PRLSkin.h"

static const CGFloat FieldX = 42, FieldWidth = 236, SmallestField = 31, Margin = 7;
static const int LargestLineCount = 5;
static const CGFloat SendSize = 31;
static const CGFloat ThumbnailSize = 50, ThumbnailRow = 60;
enum { LargestPhotoCount = 5 };

// The picture of the button is small. The area for the finger is larger.
@interface PRLSendButton : UIButton
@end

@implementation PRLSendButton
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(CGRectInset(self.bounds, -8, -8), point);
}
@end

@interface PRLInputBar () <UITextViewDelegate>
@end

@implementation PRLInputBar {
    UIImageView *_fieldPicture;
    UILabel *_placeholder;
    UIButton *_sendButton, *_cameraButton;
    int _expectedPhotos;
    UIImageView *_sendSign;
    NSMutableArray *_photos, *_thumbnails;
    CGFloat _fieldHeight;
}

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _photos = [NSMutableArray array];
        _thumbnails = [NSMutableArray array];
        _fieldHeight = SmallestField;
        // The leather is as high as the largest bar. The part below the screen is not visible.
        [self addSubview:[[UIImageView alloc] initWithImage:Picture(@"bar-bottom")]];
        UIImageView *shadow =
            [[UIImageView alloc] initWithImage:StretchedPicture(@"bar-shadow-up", 0, 0, 0, 0)];
        shadow.frame = CGRectMake(0, -6, 320, 6);
        [self addSubview:shadow];
        [self addField];
        _cameraButton = [self addButton:Tr(@"Photo")
                                   kind:[UIButton class]
                                 action:@selector(addPhoto)];
        [_cameraButton setImage:Picture(@"sign-camera") forState:UIControlStateNormal];
        [self addSendButton];
        [self updateButtons];
    }
    return self;
}

- (void)addSendButton {
    _sendButton = [self addButton:Tr(@"Send") kind:[PRLSendButton class] action:@selector(send)];
    [_sendButton setBackgroundImage:Picture(@"send-down") forState:UIControlStateHighlighted];
    _sendSign = [[UIImageView alloc] initWithImage:Picture(@"sign-send")];
    _sendSign.center = CGPointMake(SendSize / 2, SendSize / 2);
    [_sendButton addSubview:_sendSign];
}

- (UIButton *)addButton:(NSString *)label kind:(Class)kind action:(SEL)action {
    UIButton *button = [kind buttonWithType:UIButtonTypeCustom];
    button.accessibilityLabel = label;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:button];
    return button;
}

- (void)addField {
    _fieldPicture = [[UIImageView alloc] initWithImage:StretchedPicture(@"field", 14, 14, 15, 14)];
    [self addSubview:_fieldPicture];
    _field = [[UITextView alloc] initWithFrame:CGRectZero];
    _field.backgroundColor = [UIColor clearColor];
    _field.font = PRLFont(16);
    _field.textColor = PRLInk;
    _field.delegate = self;
    _field.scrollsToTop = NO;
    _field.accessibilityLabel = Tr(@"Message");
    [self addSubview:_field];
    _placeholder = MakeLabel(CGRectZero, PRLFont(16), RGBColor(0x8a7868), nil, 0);
    _placeholder.text = Tr(@"Message");
    [self addSubview:_placeholder];
}

// ---- layout ----

- (CGFloat)photoHeight {
    return _photos.count ? ThumbnailRow : 0;
}

- (CGFloat)neededHeight {
    return self.photoHeight + _fieldHeight + 2 * Margin - 1;
}

- (void)layoutSubviews {
    CGFloat top = self.photoHeight + Margin, bottom = top + _fieldHeight;
    _fieldPicture.frame = CGRectMake(FieldX, top, FieldWidth, _fieldHeight);
    // A text view has a margin of 8 points around its text.
    _field.frame = CGRectMake(FieldX + 4, top - 2, FieldWidth - 10, _fieldHeight + 2);
    _placeholder.frame = CGRectMake(FieldX + 12, top + 5, 180, 20);
    _cameraButton.frame = CGRectMake(0, bottom - 37, FieldX, PRLBarHeight);
    _sendButton.frame = CGRectMake(320 - 5 - SendSize, bottom - SendSize, SendSize, SendSize);
    [_thumbnails enumerateObjectsUsingBlock:^(UIView *view, NSUInteger i, BOOL *stop) {
        view.frame = CGRectMake(FieldX + i * (ThumbnailSize + 5), 8, ThumbnailSize, ThumbnailSize);
    }];
}

- (void)updateHeight {
    CGFloat lineHeight = ceilf(_field.font.lineHeight);
    CGFloat textHeight = [_field sizeThatFits:CGSizeMake(FieldWidth - 10, 1000)].height - 16;
    CGFloat lines = MIN(LargestLineCount, MAX(1, roundf(textHeight / lineHeight)));
    CGFloat height = SmallestField + (lines - 1) * lineHeight;
    BOOL isNew = height != _fieldHeight;
    _fieldHeight = height;
    [self setNeedsLayout];
    if (isNew) [_delegate inputBarDidChangeHeight];
}

// ---- text ----

- (NSString *)text {
    return _field.text;
}

- (void)setText:(NSString *)text {
    _field.text = text;
    [self textViewDidChange:_field];
}

- (void)textViewDidChange:(UITextView *)field {
    _placeholder.hidden = field.text.length > 0;
    [self updateHeight];
    [self updateButtons];
}

// ---- buttons ----

- (void)setIsRunning:(BOOL)isRunning {
    _isRunning = isRunning;
    [self updateButtons];
}

- (void)updateButtons {
    BOOL canSend = !_expectedPhotos && (PRLTrimmed(_field.text).length || _photos.count);
    NSString *background = _isRunning || canSend ? @"send" : @"send-off";
    [_sendButton setBackgroundImage:Picture(background) forState:UIControlStateNormal];
    _sendSign.image = Picture(_isRunning ? @"sign-stop" : @"sign-send");
    _sendButton.accessibilityLabel = _isRunning ? Tr(@"Stop") : Tr(@"Send");
    _sendButton.enabled = _isRunning || canSend;
    _sendButton.adjustsImageWhenDisabled = NO;
}

- (void)send {
    if (_isRunning)
        [_delegate inputBarStop];
    else
        [_delegate inputBarSend];
}

- (void)addPhoto {
    if (_photos.count < LargestPhotoCount) [_delegate inputBarAddPhoto];
}

- (void)clear {
    for (UIView *view in _thumbnails)
        [view removeFromSuperview];
    [_thumbnails removeAllObjects];
    [_photos removeAllObjects];
    self.text = @"";
    [_delegate inputBarDidChangeHeight];
}

// ---- photos ----

- (void)expectPhoto {
    _expectedPhotos++;
    [self updateButtons];
}

- (void)addPhoto:(PRLPhoto *)photo {
    _expectedPhotos--;
    [_photos addObject:photo];
    UIButton *view = [UIButton buttonWithType:UIButtonTypeCustom];
    view.accessibilityLabel = Tr(@"Remove Photo");
    [view addTarget:self
                  action:@selector(removePhoto:)
        forControlEvents:UIControlEventTouchUpInside];
    UIImageView *picture = [[UIImageView alloc] initWithImage:photo.thumbnail];
    picture.frame = CGRectMake(0, 0, ThumbnailSize, ThumbnailSize);
    picture.contentMode = UIViewContentModeScaleAspectFill;
    picture.clipsToBounds = YES;
    [view addSubview:picture];
    UIImageView *cross = [[UIImageView alloc] initWithImage:Picture(@"sign-remove")];
    cross.center = CGPointMake(ThumbnailSize - 10, 10);
    [view addSubview:cross];
    [self addSubview:view];
    [_thumbnails addObject:view];
    [self photosDidChange];
}

- (void)removePhoto:(UIButton *)view {
    NSUInteger index = [_thumbnails indexOfObject:view];
    if (index == NSNotFound) return;
    [view removeFromSuperview];
    [_thumbnails removeObjectAtIndex:index];
    [_photos removeObjectAtIndex:index];
    [self photosDidChange];
}

- (void)photosDidChange {
    [self updateButtons];
    [self setNeedsLayout];
    [_delegate inputBarDidChangeHeight];
}

@end
