#import "PRLRowList.h"
#import "PRLSkin.h"

static const CGFloat EndMargin = 14;
static const CGFloat Ahead = 120; // see isPreparingRows

// ---- the view of a row ----

@interface PRLRowView : UIView
@property (nonatomic, strong) PRLRow *row;
@property (nonatomic, weak) PRLRowList *list;
@end

@implementation PRLRowView {
    PRLAction *_touchedAction;
    UIActivityIndicatorView *_spinner;
}

- (void)setRow:(PRLRow *)row {
    _row = row;
    _touchedAction = nil;
    [self setNeedsDisplay];
    if (row.isWaiting && !_spinner) {
        _spinner = [[UIActivityIndicatorView alloc]
            initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        [self addSubview:_spinner];
    }
    _spinner.hidden = !row.isWaiting;
    _spinner.center = CGPointMake(PRLPageMargin + 8, row.gap + 13);
    if (row.isWaiting)
        [_spinner startAnimating];
    else
        [_spinner stopAnimating];
}

// One view draws the complete row. This is a lot faster than a view for each part.
- (void)drawRect:(CGRect)rect {
    CGContextTranslateCTM(UIGraphicsGetCurrentContext(), 0, _row.gap);
    if (_touchedAction) {
        [[UIColor colorWithRed:.62 green:.3 blue:.14 alpha:.2] set];
        [[UIBezierPath bezierPathWithRoundedRect:_touchedAction.frame cornerRadius:6] fill];
    }
    [_row drawContent];
}

- (void)showTouch:(PRLAction *)action {
    if (!action && !_touchedAction) return;
    _touchedAction = action;
    [self setNeedsDisplay];
}

- (PRLAction *)actionOfTouches:(NSSet *)touches {
    CGPoint point = [touches.anyObject locationInView:self];
    return [_row actionAt:CGPointMake(point.x, point.y - _row.gap)];
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    [self showTouch:[self actionOfTouches:touches]];
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    PRLAction *action = _touchedAction;
    [self showTouch:nil];
    if (action && [self actionOfTouches:touches].kind == action.kind)
        [_list.rowDelegate didTouch:action inRow:_row];
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    [self showTouch:nil];
}

- (BOOL)isAccessibilityElement {
    return _row.spokenText.length > 0;
}

- (NSString *)accessibilityLabel {
    return _row.spokenText;
}

@end

// ---- the list ----

@implementation PRLRowList {
    NSMutableArray *_views, *_freeViews;
    NSMutableData *_tops; // CGFloat for each row, and one more for the end
}

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _views = [NSMutableArray array];
        _freeViews = [NSMutableArray array];
        _tops = [NSMutableData dataWithLength:sizeof(CGFloat)];
        self.alwaysBounceVertical = YES;
        self.backgroundColor = [UIColor clearColor];
    }
    return self;
}

- (void)setIsPreparingRows:(BOOL)isPreparingRows {
    _isPreparingRows = isPreparingRows;
    [self setNeedsLayout];
}

- (const CGFloat *)tops {
    return _tops.bytes;
}

- (void)setRows:(NSArray *)rows {
    NSUInteger oldIndex = [self indexAt:self.contentOffset.y];
    PRLRow *first = oldIndex < _rows.count ? _rows[oldIndex] : nil;
    CGFloat oldTop = first ? self.tops[oldIndex] : 0;

    _rows = [rows copy];
    _tops = [NSMutableData dataWithLength:(rows.count + 1) * sizeof(CGFloat)];
    CGFloat *tops = _tops.mutableBytes, top = 0;
    NSUInteger i = 0;
    for (PRLRow *row in rows) {
        tops[i++] = top;
        top += row.height;
    }
    tops[i] = top;
    self.contentSize = CGSizeMake(self.bounds.size.width, top + EndMargin);

    NSUInteger newIndex = first ? [_rows indexOfObjectIdenticalTo:first] : NSNotFound;
    if (newIndex != NSNotFound && tops[newIndex] != oldTop)
        self.contentOffset = CGPointMake(0, self.contentOffset.y + tops[newIndex] - oldTop);
    [self setNeedsLayout];
}

// The row at this height. A binary search, because this runs for each frame.
- (NSUInteger)indexAt:(CGFloat)y {
    const CGFloat *tops = self.tops;
    NSUInteger low = 0, high = _rows.count;
    while (low < high) {
        NSUInteger middle = (low + high) / 2;
        if (tops[middle + 1] > y)
            high = middle;
        else
            low = middle + 1;
    }
    return low;
}

- (CGFloat)lowestOffset {
    return MAX(0, self.contentSize.height + self.contentInset.bottom - self.bounds.size.height);
}

- (CGFloat)topOfRow:(PRLRow *)row {
    NSUInteger index = [_rows indexOfObjectIdenticalTo:row];
    return index == NSNotFound ? 0 : self.tops[index];
}

- (PRLRow *)rowAt:(CGPoint)point {
    NSUInteger index = [self indexAt:point.y];
    return index < _rows.count ? _rows[index] : nil;
}

// UIScrollView calls this for each frame while it moves.
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat top = self.contentOffset.y, ahead = _isPreparingRows ? Ahead : 0;
    NSUInteger start = [self indexAt:MAX(0, top - ahead)];
    NSUInteger end = MIN(_rows.count, [self indexAt:top + self.bounds.size.height + ahead] + 1);

    NSMutableIndexSet *missing =
        [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(start, MAX(start, end) - start)];
    for (PRLRowView *view in [_views copy]) {
        NSUInteger index =
            [_rows indexOfObjectIdenticalTo:view.row
                                    inRange:NSMakeRange(start, MAX(start, end) - start)];
        if (index == NSNotFound) {
            view.hidden = YES;
            [_views removeObjectIdenticalTo:view];
            [_freeViews addObject:view];
        } else {
            [missing removeIndex:index];
            [self place:view at:index];
        }
    }
    [missing enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) {
        PRLRowView *view = [self freeView];
        view.row = _rows[index];
        [self place:view at:index];
        [_views addObject:view];
    }];
}

- (void)place:(PRLRowView *)view at:(NSUInteger)index {
    CGFloat top = self.tops[index], height = self.tops[index + 1] - top;
    CGRect frame = CGRectMake(0, top, self.bounds.size.width, height);
    if (!CGRectEqualToRect(view.frame, frame)) view.frame = frame;
}

- (PRLRowView *)freeView {
    PRLRowView *view = _freeViews.lastObject;
    if (view) {
        [_freeViews removeLastObject];
        view.hidden = NO;
        return view;
    }
    view = [[PRLRowView alloc] initWithFrame:CGRectZero];
    view.list = self;
    view.backgroundColor = [UIColor clearColor];
    view.contentMode = UIViewContentModeTopLeft;
    [self insertSubview:view atIndex:0]; // below the scroll bars
    return view;
}

@end
