// A program on a card. A long program has several rows.
#import "PRLCard.h"
#import "PRLCodeColors.h"
#import "PRLCore.h"
#import "PRLRow.h"
#import "PRLSkin.h"

static const NSUInteger LinesInRow = 12;
static const CGFloat Padding = 10; // left and right of the text
static const CGFloat CopyWidth = 60;

@implementation PRLCodeRow {
    PRLTextLayout *_text;
    NSString *_language;
    NSString *_program; // only in the first row, for the copy button
    BOOL _isLast;
}

+ (NSArray *)rowsOfBlock:(PRLBlock *)block sizeStep:(int)sizeStep {
    NSArray *lines = [block.text componentsSeparatedByString:@"\n"];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger start = 0; start < lines.count; start += LinesInRow) {
        NSRange range = NSMakeRange(start, MIN(LinesInRow, lines.count - start));
        NSString *part = [[lines subarrayWithRange:range] componentsJoinedByString:@"\n"];
        PRLCodeRow *row = [PRLCodeRow new];
        row->_text = [[PRLTextLayout alloc] initWithRuns:PRLRunsOfCode(part, block.language)
                                                    kind:PRLTextCode
                                                   width:PRLTextWidth - 2 * Padding
                                                sizeStep:sizeStep];
        row->_language = block.language;
        row->_program = start ? nil : block.text;
        row->_isLast = NSMaxRange(range) == lines.count;
        [rows addObject:row];
    }
    return rows;
}

- (CGFloat)textTop {
    return _program ? PRLCardHeadHeight + 7 : 0;
}

- (CGFloat)contentHeight {
    return self.textTop + _text.size.height + (_isLast ? 12 : 0);
}

- (void)drawContent {
    CGFloat height = self.contentHeight, top = self.textTop, end = _isLast ? 18 : 0;
    if (_program) PRLDrawCardHead(PRLCardHeadHeight);
    CGFloat middle = _program ? PRLCardHeadHeight + 2 : 0;
    if (height - end > middle) PRLDrawCardMiddle(middle, height - end - middle);
    if (_isLast) PRLDrawCardEnd(height - end, end);
    if (_program) {
        [PRLFadedInk set];
        NSString *name = _language.length ? _language : Tr(@"Text");
        [name drawInRect:CGRectMake(PRLPageMargin + Padding, 6, 160, 16)
                 withFont:PRLBoldFont(12)
            lineBreakMode:NSLineBreakByTruncatingTail];
        [PRLRust set];
        [Tr(@"Copy") drawInRect:CGRectMake(self.copyFrame.origin.x, 6, CopyWidth - Padding, 16)
                       withFont:PRLBoldFont(12)
                  lineBreakMode:NSLineBreakByClipping
                      alignment:NSTextAlignmentRight];
    }
    [_text drawAt:CGPointMake(PRLPageMargin + Padding, top)];
}

- (CGRect)copyFrame {
    return CGRectMake(PRLPageMargin + PRLTextWidth - CopyWidth, 0, CopyWidth, PRLCardHeadHeight);
}

- (PRLAction *)actionAt:(CGPoint)point {
    if (!_program || !CGRectContainsPoint(CGRectInset(self.copyFrame, -10, -9), point)) return nil;
    return [PRLAction kind:PRLActionCopy value:_program frame:self.copyFrame];
}

- (NSString *)spokenText {
    return _program;
}

@end
