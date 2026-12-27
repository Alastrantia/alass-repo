// The rows around an answer: what Claude does now, what it did, sources, buttons and problems.
#import "PRLCore.h"
#import "PRLRow.h"
#import "PRLSkin.h"

static const CGFloat SignSize = 20;
static const CGFloat TextX = 40; // right of a sign

static void DrawText(NSString *text, UIFont *font, UIColor *color, CGRect frame,
                     NSTextAlignment alignment) {
    [color set];
    [text drawInRect:frame
             withFont:font
        lineBreakMode:NSLineBreakByTruncatingTail
            alignment:alignment];
}

static CGFloat WidthOf(NSString *text, UIFont *font) {
    return ceilf([text sizeWithFont:font].width);
}

@implementation PRLStatusRow {
    NSString *_text;
}

- (id)initWithText:(NSString *)text {
    if ((self = [super init])) _text = [text copy];
    return self;
}

- (CGFloat)contentHeight {
    return 26;
}

- (BOOL)isWaiting {
    return YES;
}

- (void)drawContent {
    DrawText(_text, PRLFont(14), PRLFadedInk, CGRectMake(TextX, 4, 264, 18), NSTextAlignmentLeft);
}

- (NSString *)spokenText {
    return _text;
}

@end

@implementation PRLStepsRow {
    NSString *_text;
    BOOL _isSearch, _isOpen, _canOpen;
}

- (id)initWithText:(NSString *)text
          isSearch:(BOOL)isSearch
            isOpen:(BOOL)isOpen
           canOpen:(BOOL)canOpen {
    if ((self = [super init])) {
        _text = [text copy];
        _isSearch = isSearch;
        _isOpen = isOpen;
        _canOpen = canOpen;
    }
    return self;
}

- (CGFloat)contentHeight {
    return 26;
}

- (void)drawContent {
    UIFont *font = PRLFont(14);
    [Picture(_isSearch ? @"sign-search" : @"sign-thinking")
        drawAtPoint:CGPointMake(PRLPageMargin - 2, 3)];
    DrawText(_text, font, PRLFadedInk, CGRectMake(TextX, 4, 240, 18), NSTextAlignmentLeft);
    if (!_canOpen) return;
    // A small triangle: it points down if the details are open.
    CGPoint middle = CGPointMake(TextX + MIN(240, WidthOf(_text, font)) + 11, 13);
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGPoint points[] = {{-2, -4}, {3, 0}, {-2, 4}};
    for (int i = 0; i < 3; i++) {
        CGPoint offset = _isOpen ? CGPointMake(-points[i].y, points[i].x) : points[i];
        CGPoint point = CGPointMake(middle.x + offset.x, middle.y + offset.y);
        i ? [path addLineToPoint:point] : [path moveToPoint:point];
    }
    [path closePath];
    [PRLFadedInk set];
    [path fill];
}

- (PRLAction *)actionAt:(CGPoint)point {
    if (!_canOpen) return nil;
    CGRect frame = CGRectMake(PRLPageMargin - 6, 0, TextX + WidthOf(_text, PRLFont(14)) + 12, 26);
    return [PRLAction kind:PRLActionToggleSteps value:nil frame:frame];
}

- (NSString *)spokenText {
    return _text;
}

@end

@implementation PRLNoteRow {
    PRLTextLayout *_text;
    NSString *_link, *_number, *_host, *_spokenText;
}

- (id)initWithText:(NSString *)text
              link:(NSString *)link
            number:(int)number
          sizeStep:(int)sizeStep {
    if (!(self = [super init])) return nil;
    _link = [link copy];
    _host = link ? PRLHostOfURL(link) : nil;
    _spokenText = [text copy];
    if (number) _number = [NSString stringWithFormat:@"%d", number];
    PRLRun *run = [PRLRun new];
    run.text = text;
    NSArray *runs = link ? @[ run ] : PRLRunsOfText(text, NO); // thoughts can contain Markdown
    _text = [[PRLTextLayout alloc] initWithRuns:runs
                                           kind:PRLTextNote
                                          width:PRLPageMargin + PRLTextWidth - TextX
                                       sizeStep:sizeStep];
    return self;
}

- (CGFloat)contentHeight {
    return _text.size.height + (_host ? 16 : 0);
}

- (void)drawContent {
    [_text drawAt:CGPointMake(TextX, 0)];
    if (_host)
        DrawText(_host, PRLFont(12), PRLRust, CGRectMake(TextX, _text.size.height - 1, 264, 15),
                 NSTextAlignmentLeft);
    if (_number)
        DrawText(_number, PRLBoldFont(12), PRLRust, CGRectMake(10, 1, 20, 15),
                 NSTextAlignmentRight);
}

- (PRLAction *)actionAt:(CGPoint)point {
    if (!_link) return nil;
    CGRect frame = CGRectMake(TextX - 6, -2, PRLPageMargin + PRLTextWidth - TextX + 12,
                              self.contentHeight + 3);
    return [PRLAction kind:PRLActionOpen value:_link frame:frame];
}

- (NSString *)spokenText {
    return _spokenText;
}

@end

@implementation PRLFooterRow

static const CGFloat FooterHeight = 40, ButtonWidth = 44;
static const PRLActionKind buttonActions[] = {PRLActionCopy, PRLActionShare, PRLActionRetry};
enum { ButtonCount = 3 };

- (NSString *)sourceText {
    if (!_sourceCount) return nil;
    return _sourceCount == 1 ? Tr(@"1 source")
                             : [NSString stringWithFormat:Tr(@"%d sources"), (int)_sourceCount];
}

- (CGFloat)contentHeight {
    return FooterHeight;
}

- (CGRect)frameOfButton:(int)index {
    return CGRectMake(PRLPageMargin - 12 + index * ButtonWidth, 0, ButtonWidth, FooterHeight);
}

- (void)drawContent {
    static NSString *const signs[] = {@"sign-copy", @"sign-share", @"sign-again"};
    for (int i = 0; _hasButtons && i < ButtonCount; i++) {
        CGPoint corner = [self frameOfButton:i].origin;
        [Picture(signs[i]) drawAtPoint:CGPointMake(corner.x + 12, (FooterHeight - SignSize) / 2)];
    }
    if (_sourceCount)
        DrawText(self.sourceText, PRLBoldFont(13), PRLRust, CGRectMake(180, 12, 124, 18),
                 NSTextAlignmentRight);
}

- (PRLAction *)actionAt:(CGPoint)point {
    for (int i = 0; _hasButtons && i < ButtonCount; i++) {
        CGRect frame = [self frameOfButton:i];
        if (CGRectContainsPoint(frame, point))
            return [PRLAction kind:buttonActions[i] value:_text frame:CGRectInset(frame, 3, 3)];
    }
    CGFloat width = WidthOf(self.sourceText, PRLBoldFont(13)) + 16;
    CGRect frame = CGRectMake(PRLPageMargin + PRLTextWidth + 8 - width, 6, width, 28);
    if (!_sourceCount || !CGRectContainsPoint(CGRectInset(frame, -10, -8), point)) return nil;
    return [PRLAction kind:PRLActionToggleSources value:nil frame:frame];
}

- (NSString *)spokenText {
    return self.sourceText;
}

@end

@implementation PRLProblemRow {
    PRLTextLayout *_text;
    NSString *_button, *_spokenText;
    PRLActionKind _action;
}

- (id)initWithText:(NSString *)text button:(NSString *)button action:(PRLActionKind)kind {
    if (!(self = [super init])) return nil;
    PRLRun *run = [PRLRun new];
    run.text = _spokenText = text;
    _text = [[PRLTextLayout alloc] initWithRuns:@[ run ]
                                           kind:PRLTextNote
                                          width:PRLPageMargin + PRLTextWidth - TextX
                                       sizeStep:2];
    _button = button;
    _action = kind;
    return self;
}

- (CGFloat)contentHeight {
    return MAX(22, _text.size.height) + (_button ? 34 : 0);
}

- (void)drawContent {
    [Picture(@"sign-warning") drawAtPoint:CGPointMake(PRLPageMargin - 2, 0)];
    [_text drawAt:CGPointMake(TextX, 1)];
    if (_button)
        DrawText(_button, PRLBoldFont(15), PRLRust,
                 CGRectMake(TextX, self.contentHeight - 27, 264, 20), NSTextAlignmentLeft);
}

- (PRLAction *)actionAt:(CGPoint)point {
    if (!_button || point.y < self.contentHeight - 40) return nil;
    CGRect frame =
        CGRectMake(TextX - 8, self.contentHeight - 32, WidthOf(_button, PRLBoldFont(15)) + 16, 30);
    return [PRLAction kind:_action value:nil frame:frame];
}

- (NSString *)spokenText {
    return _spokenText;
}

@end
