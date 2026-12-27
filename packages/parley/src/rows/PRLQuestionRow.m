// A question of the user: a glossy bubble at the right side, with photos above it.
#import "PRLRow.h"
#import "PRLSkin.h"

static const CGFloat LargestTextWidth = 218;
static const CGFloat TextLeft = 14, TextRight = 20, TextTop = 9, TextBottom = 11; // in the bubble
static const CGFloat BubbleRight = 314; // the tip of its tail
static const CGFloat PhotoSize = 130, PhotoFrame = 5, PhotoGap = 8;

@implementation PRLQuestionRow {
    PRLTextLayout *_text;
    NSArray *_photos; // paths of the small versions
    NSArray *_photoFrames;
    CGFloat _photoHeight;
    NSString *_spokenText;
}

- (id)initWithText:(NSString *)text photos:(NSArray *)paths sizeStep:(int)sizeStep {
    if (!(self = [super init])) return nil;
    _spokenText = [text copy];
    if (text.length) {
        PRLRun *run = [PRLRun new]; // the text of the user is not Markdown
        run.text = text;
        _text = [[PRLTextLayout alloc] initWithRuns:@[ run ]
                                               kind:PRLTextQuestion
                                              width:LargestTextWidth
                                           sizeStep:sizeStep];
    }
    _photos = [paths copy];
    [self placePhotos];
    return self;
}

// Two photos in a line, from the right side.
- (void)placePhotos {
    NSMutableArray *frames = [NSMutableArray array];
    CGFloat x = 308, y = 0, lineHeight = 0;
    for (NSString *path in _photos) {
        CGSize size =
            [UIImage imageWithContentsOfFile:path].size; // reads only the start of the file
        CGFloat scale = PhotoSize / MAX(1, MAX(size.width, size.height));
        size = CGSizeMake(roundf(size.width * scale) + 2 * PhotoFrame,
                          roundf(size.height * scale) + 2 * PhotoFrame);
        if (x - size.width < 20) {
            x = 308;
            y += lineHeight + PhotoGap;
            lineHeight = 0;
        }
        x -= size.width;
        [frames addObject:[NSValue valueWithCGRect:(CGRect){{x, y}, size}]];
        x -= PhotoGap;
        lineHeight = MAX(lineHeight, size.height);
    }
    _photoFrames = frames;
    _photoHeight = frames.count ? y + lineHeight + PhotoGap : 0;
}

- (CGFloat)contentHeight {
    return _photoHeight + (_text ? _text.size.height + TextTop + TextBottom : 0);
}

- (void)drawPhotos {
    CGContextRef context = UIGraphicsGetCurrentContext();
    for (NSUInteger i = 0; i < _photos.count; i++) {
        CGRect frame = [_photoFrames[i] CGRectValue];
        CGContextSaveGState(context);
        CGContextSetShadowWithColor(context, CGSizeMake(0, 1), 3,
                                    [UIColor colorWithWhite:0 alpha:.45].CGColor);
        [[UIColor whiteColor] set];
        UIRectFill(frame);
        CGContextRestoreGState(context);
        [[UIImage imageWithContentsOfFile:_photos[i]]
            drawInRect:CGRectInset(frame, PhotoFrame, PhotoFrame)];
    }
}

- (void)drawContent {
    [self drawPhotos];
    if (!_text) return;
    CGFloat width = MAX(48, _text.size.width + TextLeft + TextRight);
    CGRect bubble =
        CGRectMake(BubbleRight - width, _photoHeight, width, self.contentHeight - _photoHeight);
    [StretchedPicture(@"bubble", 18, 19, 20, 26) drawInRect:bubble];
    [_text drawAt:CGPointMake(bubble.origin.x + TextLeft, bubble.origin.y + TextTop)];
}

- (PRLAction *)actionAt:(CGPoint)point {
    for (NSUInteger i = 0; i < _photos.count; i++) {
        CGRect frame = [_photoFrames[i] CGRectValue];
        if (CGRectContainsPoint(frame, point))
            return [PRLAction kind:PRLActionPhoto value:_photos[i] frame:frame];
    }
    return nil;
}

- (NSString *)spokenText {
    return _spokenText;
}

@end
