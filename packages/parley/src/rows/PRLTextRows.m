// The rows with normal text: paragraphs, headings, lists, quotes and lines.
#import "PRLCore.h"
#import "PRLRow.h"
#import "PRLSkin.h"

static const CGFloat IndentWidth = 22; // for each level of a list
static const CGFloat QuoteIndent = 26;

static PRLTextKind KindOfBlock(PRLBlock *block) {
    if (block.kind == PRLBlockHeading)
        return block.level == 1   ? PRLTextHeading1
               : block.level == 2 ? PRLTextHeading2
                                  : PRLTextHeading3;
    return block.isQuote ? PRLTextQuote : PRLTextAnswer;
}

@implementation PRLTextRow {
    PRLTextLayout *_text, *_marker;
    CGFloat _x;
    NSString *_plainText;
}

- (id)initWithBlock:(PRLBlock *)block sizeStep:(int)sizeStep {
    if (!(self = [super init])) return nil;
    int level = block.kind == PRLBlockHeading ? 0 : MIN(block.level, 4);
    _x = PRLPageMargin + level * IndentWidth + (block.isQuote ? QuoteIndent : 0);
    CGFloat width = PRLPageMargin + PRLTextWidth - _x;
    PRLTextKind kind = KindOfBlock(block);
    NSArray *runs = PRLRunsOfText(block.text, block.isOpen);
    _text = [[PRLTextLayout alloc] initWithRuns:runs kind:kind width:width sizeStep:sizeStep];
    _plainText = [[runs valueForKey:@"text"] componentsJoinedByString:@""];
    if (block.marker) {
        PRLRun *run = [PRLRun new];
        run.text = block.marker;
        _marker = [[PRLTextLayout alloc] initWithRuns:@[ run ]
                                                 kind:kind
                                                width:60
                                             sizeStep:sizeStep];
        _plainText = [NSString stringWithFormat:@"%@ %@", block.marker, _plainText];
    }
    return self;
}

- (CGFloat)contentHeight {
    return MAX(_text.size.height, _marker.size.height);
}

- (void)drawContent {
    [_marker
        drawAt:CGPointMake(_x - 7 - _marker.size.width, 0)]; // the numbers end at the same column
    [_text drawAt:CGPointMake(_x, 0)];
    if (!_startsQuote) return;
    [[PRLRust colorWithAlphaComponent:.55] set];
    [@"“" drawAtPoint:CGPointMake(PRLPageMargin, -4)
             withFont:[UIFont fontWithName:@"Palatino-Bold" size:44]];
}

- (PRLAction *)actionAt:(CGPoint)point {
    CGRect frame;
    PRLRun *run = [_text runAt:CGPointMake(point.x - _x, point.y) frame:&frame];
    if (!run) return nil;
    frame = CGRectOffset(frame, _x, 0);
    if (run.link) return [PRLAction kind:PRLActionOpen value:run.link frame:frame];
    return [PRLAction kind:PRLActionToggleSources value:run.text frame:frame];
}

- (NSString *)spokenText {
    return _plainText;
}

@end

@implementation PRLRuleRow

- (CGFloat)contentHeight {
    return 2;
}

- (void)drawContent {
    [Picture(@"line") drawInRect:CGRectMake(110, 0, 100, 2)];
}

@end
