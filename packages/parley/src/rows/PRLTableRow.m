// A table on a card. Each row of the table is a row of the list.
#import "PRLCard.h"
#import "PRLRow.h"
#import "PRLSkin.h"

static const CGFloat Padding = 8;    // left and right of the text in a cell
static const CGFloat RowPadding = 5; // above and below it
static const CGFloat SmallestColumn = 40;

// Gives each column its natural width if there is room. If not, wide columns share the rest.
static void FitColumns(CGFloat *widths, NSUInteger count, CGFloat room) {
    BOOL isFixed[count];
    memset(isFixed, 0, sizeof isFixed);
    CGFloat rest = room;
    NSUInteger open = count;
    BOOL hasChange = YES;
    while (hasChange && open) {
        hasChange = NO;
        for (NSUInteger i = 0; i < count; i++) {
            if (isFixed[i] || widths[i] > rest / open) continue;
            isFixed[i] = hasChange = YES;
            rest -= widths[i];
            open--;
        }
    }
    CGFloat total = 0;
    for (NSUInteger i = 0; i < count; i++)
        total += isFixed[i] ? 0 : widths[i];
    for (NSUInteger i = 0; i < count; i++)
        if (!isFixed[i]) widths[i] = MAX(SmallestColumn, floorf(rest * widths[i] / total));
    // All fit: spread the free room, so that the table has the width of the card.
    if (!open)
        for (NSUInteger i = 0; i < count; i++)
            widths[i] += floorf(rest / count);
}

@implementation PRLTableRow {
    NSArray *_cells; // of PRLTextLayout
    NSArray *_positions;
    BOOL _isHead, _isLast;
    CGFloat _textHeight;
    NSString *_spokenText;
}

static PRLTextLayout *LayoutOfCell(NSString *text, BOOL isHead, CGFloat width, int sizeStep) {
    if (isHead) text = [NSString stringWithFormat:@"**%@**", text];
    return [[PRLTextLayout alloc] initWithRuns:PRLRunsOfText(text, isHead && text.length <= 4)
                                          kind:PRLTextCell
                                         width:width
                                      sizeStep:sizeStep];
}

+ (NSArray *)rowsOfBlock:(PRLBlock *)block sizeStep:(int)sizeStep {
    NSUInteger columns = [block.rows[0] count], rowCount = block.rows.count;
    CGFloat widths[columns];
    memset(widths, 0, sizeof widths);
    NSMutableArray *measured = [NSMutableArray array]; // all cells, each one in a single line
    for (NSUInteger row = 0; row < rowCount; row++)
        for (NSUInteger i = 0; i < columns; i++) {
            PRLTextLayout *cell = LayoutOfCell(block.rows[row][i], !row, 1000, sizeStep);
            widths[i] = MAX(widths[i], cell.size.width + 2 * Padding + 1);
            [measured addObject:cell];
        }
    FitColumns(widths, columns, PRLTextWidth);

    NSMutableArray *positions = [NSMutableArray array];
    CGFloat x = PRLPageMargin;
    for (NSUInteger i = 0; i < columns; i++) {
        [positions addObject:@(x + Padding)];
        x += widths[i];
    }
    NSMutableArray *result = [NSMutableArray array];
    for (NSUInteger number = 0; number < rowCount; number++) {
        PRLTableRow *row = [PRLTableRow new];
        NSMutableArray *cells = [NSMutableArray array];
        for (NSUInteger i = 0; i < columns; i++) {
            PRLTextLayout *cell = measured[number * columns + i];
            CGFloat room = widths[i] - 2 * Padding;
            if (cell.size.width > room)
                cell = LayoutOfCell(block.rows[number][i], !number, room, sizeStep);
            row->_textHeight = MAX(row->_textHeight, cell.size.height);
            [cells addObject:cell];
        }
        row->_cells = cells;
        row->_positions = positions;
        row->_isHead = !number;
        row->_isLast = number == rowCount - 1;
        row->_spokenText = [block.rows[number] componentsJoinedByString:@", "];
        [result addObject:row];
    }
    return result;
}

- (CGFloat)contentHeight {
    return _textHeight + 2 * RowPadding + (_isLast ? 5 : 0);
}

- (void)drawContent {
    CGFloat height = self.contentHeight;
    if (_isHead) {
        PRLDrawCardHead(_isLast ? height - 5 : height);
    } else {
        CGFloat end = _isLast ? 18 : 0;
        PRLDrawCardMiddle(0, height - end);
        if (_isLast) PRLDrawCardEnd(height - end, end);
        if (!_isLast) {
            [RGBColor(0xe8dcc6) set];
            UIRectFill(CGRectMake(PRLPageMargin, height - .5, PRLTextWidth, .5));
        }
    }
    [_cells enumerateObjectsUsingBlock:^(PRLTextLayout *cell, NSUInteger i, BOOL *stop) {
        [cell drawAt:CGPointMake([_positions[i] floatValue], RowPadding)];
    }];
}

- (PRLAction *)actionAt:(CGPoint)point {
    for (NSUInteger i = 0; i < _cells.count; i++) {
        CGFloat x = [_positions[i] floatValue];
        CGRect frame;
        PRLRun *run = [_cells[i] runAt:CGPointMake(point.x - x, point.y - RowPadding) frame:&frame];
        frame = CGRectOffset(frame, x, RowPadding);
        if (run.link) return [PRLAction kind:PRLActionOpen value:run.link frame:frame];
        if (run) return [PRLAction kind:PRLActionToggleSources value:run.text frame:frame];
    }
    return nil;
}

- (NSString *)spokenText {
    return _spokenText;
}

@end
