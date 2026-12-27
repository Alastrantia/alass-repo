#import "PRLTextLayout.h"
#import <CoreText/CoreText.h>

typedef struct {
    const char *name, *bold, *italic, *boldItalic;
    CGFloat size, lineHeight;
    unsigned color;
} Look;

#define PALATINO "Palatino-Roman", "Palatino-Bold", "Palatino-Italic", "Palatino-BoldItalic"
#define PALATINO_BOLD "Palatino-Bold", "Palatino-Bold", "Palatino-BoldItalic", "Palatino-BoldItalic"
#define HELVETICA "Helvetica", "Helvetica-Bold", "Helvetica-Oblique", "Helvetica-BoldOblique"
#define COURIER "Courier", "Courier-Bold", "Courier-Oblique", "Courier-BoldOblique"
#define ITALIC "Palatino-Italic", "Palatino-BoldItalic", "Palatino-Roman", "Palatino-Bold"

static const Look looks[] = {
    [PRLTextAnswer] = {PALATINO, 17, 24, 0x3b2a20},
    [PRLTextQuestion] = {HELVETICA, 16, 20, 0x3d2417},
    [PRLTextQuote] = {ITALIC, 17, 24, 0x6b5645},
    [PRLTextCell] = {PALATINO, 15, 20, 0x3b2a20},
    [PRLTextCode] = {COURIER, 13, 17, 0x3b2a20},
    [PRLTextNote] = {HELVETICA, 13, 18, 0x7a6552},
    [PRLTextHeading1] = {PALATINO_BOLD, 22, 28, 0x3b2a20},
    [PRLTextHeading2] = {PALATINO_BOLD, 19, 25, 0x3b2a20},
    [PRLTextHeading3] = {PALATINO_BOLD, 17, 24, 0x3b2a20},
};
static const CGFloat stepSizes[] = {-2, 0, 3}; // small, medium, large
static const unsigned LinkColor = 0xa5482a, CodeColor = 0x7a3a20;
static const CGFloat SourceSize = 10, SourceRaise = 5; // the small number of a source

static NSString *const RunKey = @"PRLRun"; // an attribute for the words that need more than a font

static CGColorRef Color(unsigned value) {
    static CFMutableDictionaryRef colors;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        colors = CFDictionaryCreateMutable(NULL, 0, NULL, &kCFTypeDictionaryValueCallBacks);
    });
    const void *key = (const void *)(uintptr_t)(value + 1);
    @synchronized((__bridge id)colors) {
        CGColorRef color = (CGColorRef)CFDictionaryGetValue(colors, key);
        if (color) return color;
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGFloat parts[] = {(value >> 16 & 255) / 255., (value >> 8 & 255) / 255.,
                           (value & 255) / 255., 1};
        color = CGColorCreate(space, parts);
        CGColorSpaceRelease(space);
        CFDictionarySetValue(colors, key, color);
        CGColorRelease(color); // the dictionary keeps it
        return color;
    }
}

static CTFontRef Font(const char *name, CGFloat size) {
    static NSMutableDictionary *fonts;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ fonts = [NSMutableDictionary dictionary]; });
    NSString *key = [NSString stringWithFormat:@"%s %.1f", name, size];
    @synchronized(fonts) {
        id font = fonts[key];
        if (!font) {
            font =
                CFBridgingRelease(CTFontCreateWithName((__bridge CFStringRef) @(name), size, NULL));
            fonts[key] = font;
        }
        return (__bridge CTFontRef)font;
    }
}

static unsigned ColorOfRun(PRLRun *run, const Look *look) {
    if (run.link || run.style & PRLStyleSource) return LinkColor;
    if (run.style & PRLStyleCode) return CodeColor;
    if (run.style & PRLStyleComment) return 0x8a7a68;
    if (run.style & PRLStyleLiteral) return 0x4f7030;
    if (run.style & PRLStyleKeyword) return 0xa5482a;
    return look->color;
}

static CTFontRef FontForStyle(const Look *look, PRLStyle style, CGFloat size) {
    if (style & PRLStyleSource) return Font("Helvetica-Bold", SourceSize);
    BOOL isBold = style & PRLStyleBold, isItalic = style & PRLStyleItalic;
    if (style & PRLStyleCode) return Font(isBold ? "Courier-Bold" : "Courier", size - 1);
    return Font(isBold     ? isItalic ? look->boldItalic : look->bold
                : isItalic ? look->italic
                           : look->name,
                size);
}

static NSAttributedString *StyledText(NSArray *runs, const Look *look, CGFloat size) {
    NSMutableAttributedString *result = [NSMutableAttributedString new];
    for (PRLRun *run in runs) {
        NSMutableDictionary *attributes = [@{
            (__bridge id)kCTFontAttributeName : (__bridge id)FontForStyle(look, run.style, size),
            (__bridge id)
            kCTForegroundColorAttributeName : (__bridge id)Color(ColorOfRun(run, look)),
        } mutableCopy];
        if (run.link || run.style & (PRLStyleSource | PRLStyleCode | PRLStyleStrike))
            attributes[RunKey] = run;
        // The spaces make room for the frame around the number. A line does not break at them.
        NSString *text = run.style & PRLStyleSource
                             ? [NSString stringWithFormat:@"\u00a0%@\u00a0", run.text]
                             : run.text;
        [result appendAttributedString:[[NSAttributedString alloc] initWithString:text
                                                                       attributes:attributes]];
    }
    return result;
}

@implementation PRLTextLayout {
    NSArray *_lines; // of CTLine
    NSAttributedString *_text;
    CGFloat _baseline; // from the top of a line
    BOOL _hasMarks;    // there are links, code or similar
}

- (id)initWithRuns:(NSArray *)runs
              kind:(PRLTextKind)kind
             width:(CGFloat)width
          sizeStep:(int)sizeStep {
    if (!(self = [super init])) return nil;
    const Look *look = &looks[kind];
    // Notes, code and tables have less room, so they change by half.
    BOOL isSmall = look->size <= 15;
    CGFloat step = stepSizes[sizeStep] / (isSmall ? 2 : 1), size = look->size + step;
    _lineHeight = look->lineHeight + roundf(step * 1.3);
    _text = StyledText(runs, look, size);
    for (PRLRun *run in runs)
        if (run.link || run.style & (PRLStyleSource | PRLStyleCode | PRLStyleStrike))
            _hasMarks = YES;

    CTFontRef font = Font(look->name, size);
    CGFloat ascent = CTFontGetAscent(font), descent = CTFontGetDescent(font);
    _baseline = roundf((_lineHeight - ascent - descent) / 2 + ascent);
    [self breakLinesAt:width];
    return self;
}

- (void)breakLinesAt:(CGFloat)width {
    CTTypesetterRef typesetter =
        CTTypesetterCreateWithAttributedString((__bridge CFAttributedStringRef)_text);
    NSMutableArray *lines = [NSMutableArray array];
    CFIndex start = 0, end = _text.length;
    CGFloat longest = 0;
    while (start < end) {
        CFIndex count = CTTypesetterSuggestLineBreak(typesetter, start, width);
        if (count <= 0) break;
        id line = CFBridgingRelease(CTTypesetterCreateLine(typesetter, CFRangeMake(start, count)));
        CTLineRef lineRef = (__bridge CTLineRef)line;
        CGFloat lineWidth = CTLineGetTypographicBounds(lineRef, NULL, NULL, NULL) -
                            CTLineGetTrailingWhitespaceWidth(lineRef);
        longest = MAX(longest, lineWidth);
        [lines addObject:line];
        start += count;
    }
    CFRelease(typesetter);
    _lines = lines;
    _lineCount = lines.count;
    _size = CGSizeMake(ceilf(MIN(longest, width)), lines.count * _lineHeight);
}

// ---- draw ----

static CGRect FrameOfRun(CTLineRef line, CTRunRef run, CGFloat *ascent, CGFloat *descent) {
    CGFloat width = CTRunGetTypographicBounds(run, CFRangeMake(0, 0), ascent, descent, NULL);
    CGFloat x = CTLineGetOffsetForStringIndex(line, CTRunGetStringRange(run).location, NULL);
    return CGRectMake(x, -*descent, width, *ascent + *descent);
}

static void FillRound(CGContextRef context, CGRect frame, CGFloat radius, UIColor *color) {
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextAddPath(context,
                     [UIBezierPath bezierPathWithRoundedRect:frame cornerRadius:radius].CGPath);
    CGContextFillPath(context);
}

// Words with a background or a line. The context has its origin at the start of the base line.
static void DrawMarks(CGContextRef context, CTLineRef line, CGFloat y) {
    for (id item in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
        CTRunRef glyphs = (__bridge CTRunRef)item;
        PRLRun *run = ((__bridge NSDictionary *)CTRunGetAttributes(glyphs))[RunKey];
        if (!run) continue;
        CGFloat ascent, descent;
        CGRect frame = CGRectOffset(FrameOfRun(line, glyphs, &ascent, &descent), 0, y);
        if (run.style & PRLStyleSource) {
            CGRect badge = CGRectMake(frame.origin.x, y + SourceRaise - 3.5, frame.size.width, 14);
            FillRound(context, badge, 7, [UIColor colorWithRed:.86 green:.55 blue:.42 alpha:.28]);
        } else if (run.style & PRLStyleCode) {
            FillRound(context, CGRectMake(frame.origin.x - 1.5, y - 4.5, frame.size.width + 3, 17),
                      3, [UIColor colorWithRed:.55 green:.35 blue:.2 alpha:.12]);
        }
        if (run.link || run.style & PRLStyleStrike) {
            CGFloat height = run.link ? y - 2.5 : y + 4.5;
            CGContextSetFillColorWithColor(context, Color(run.link ? LinkColor : 0x7a6552));
            CGContextFillRect(context, CGRectMake(frame.origin.x, height, frame.size.width, .5));
        }
    }
}

static void DrawLineWithSources(CGContextRef context, CTLineRef line, CGFloat y) {
    for (id item in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
        CTRunRef glyphs = (__bridge CTRunRef)item;
        PRLRun *run = ((__bridge NSDictionary *)CTRunGetAttributes(glyphs))[RunKey];
        CGContextSetTextPosition(context, 0, y + (run.style & PRLStyleSource ? SourceRaise : 0));
        CTRunDraw(glyphs, context, CFRangeMake(0, 0));
    }
}

- (void)drawAt:(CGPoint)origin {
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    // The y axis of Core Text points up.
    CGContextTranslateCTM(context, origin.x, origin.y + _size.height);
    CGContextScaleCTM(context, 1, -1);
    CGContextSetTextMatrix(context, CGAffineTransformIdentity);
    CGFloat y = _size.height - _baseline;
    for (id item in _lines) {
        CTLineRef line = (__bridge CTLineRef)item;
        if (_hasMarks) {
            DrawMarks(context, line, y);
            DrawLineWithSources(context, line, y);
        } else {
            CGContextSetTextPosition(context, 0, y);
            CTLineDraw(line, context);
        }
        y -= _lineHeight;
    }
    CGContextRestoreGState(context);
}

// ---- touch ----

- (PRLRun *)runAt:(CGPoint)point frame:(CGRect *)frame {
    if (!_hasMarks || point.y < 0 || point.y >= _size.height) return nil;
    NSUInteger row = point.y / _lineHeight;
    CTLineRef line = (__bridge CTLineRef)_lines[row];
    for (id item in (__bridge NSArray *)CTLineGetGlyphRuns(line)) {
        CTRunRef glyphs = (__bridge CTRunRef)item;
        PRLRun *run = ((__bridge NSDictionary *)CTRunGetAttributes(glyphs))[RunKey];
        if (!run.link && !(run.style & PRLStyleSource)) continue;
        CGFloat ascent, descent;
        CGRect area = FrameOfRun(line, glyphs, &ascent, &descent);
        // A finger is large, and a source is a small number.
        CGFloat margin = MAX(4, (34 - area.size.width) / 2);
        if (point.x < area.origin.x - margin || point.x > CGRectGetMaxX(area) + margin) continue;
        *frame = CGRectMake(area.origin.x - 3, row * _lineHeight, area.size.width + 6, _lineHeight);
        return run;
    }
    return nil;
}

@end
