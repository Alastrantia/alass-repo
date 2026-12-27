// The base table cell and the section header.
#import "TASkin.h"

@implementation TARow {
    UIView *_line, *_highlight; // a groove: dark edge, then light
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        UIImageView *selection =
            [[UIImageView alloc] initWithImage:StretchedPicture(@"cell-sel", 2, 1, 2, 1)];
        self.selectedBackgroundView = selection;
        _line = [[UIView alloc] initWithFrame:CGRectZero];
        _line.backgroundColor = RGBColor(0xc6c7c9);
        [self addSubview:_line];
        _highlight = [[UIView alloc] initWithFrame:CGRectZero];
        _highlight.backgroundColor = TALift;
        [self addSubview:_highlight];
        self.backgroundColor = TASilver;
        self.contentView.backgroundColor = [UIColor clearColor];
        [self prepareLabels];
        [self tint];
    }
    return self;
}

- (void)prepareLabels {
    self.textLabel.font = TABold(17);
    self.textLabel.textColor = TAInk;
    self.detailTextLabel.font = TAFont(13);
    self.detailTextLabel.textColor = TAInk2;
    // detailTextLabel is nil in the default style; then textLabel is set two times.
    for (UILabel *label in @[ self.textLabel, self.detailTextLabel ?: self.textLabel ]) {
        label.backgroundColor = [UIColor clearColor];
        label.highlightedTextColor = [UIColor whiteColor];
        label.shadowOffset = CGSizeMake(0, 1);
    }
}

- (NSArray *)engravedLabels {
    return self.detailTextLabel ? @[ self.textLabel, self.detailTextLabel ] : @[ self.textLabel ];
}

// The shadow is amber brown on a pressed row, black in the player, white on silver.
- (void)tint {
    UIColor *shadow = self.highlighted || self.selected
                          ? [UIColor colorWithRed:0.6 green:0.3 blue:0 alpha:0.5]
                      : _dark ? [UIColor colorWithWhite:0 alpha:0.8]
                              : TALift;
    for (UILabel *label in self.engravedLabels)
        label.shadowColor = shadow;
}

- (void)setDark:(BOOL)dark {
    _dark = dark;
    _line.backgroundColor = [UIColor blackColor];
    _highlight.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
    [self tint];
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
    [self tint];
}

- (void)setSelected:(BOOL)selected animated:(BOOL)animated {
    [super setSelected:selected animated:animated];
    [self tint];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    _line.hidden = _highlight.hidden = _noLine;
    _line.frame = CGRectMake(0, size.height - 1, size.width, 0.5);
    _highlight.frame = CGRectMake(0, size.height - 0.5, size.width, 0.5);
    [self bringSubviewToFront:_line];
    [self bringSubviewToFront:_highlight];
}
@end

@implementation TASectionHead
- (instancetype)initWithTitle:(NSString *)title {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 320, 22)])) {
        UIImageView *background =
            [[UIImageView alloc] initWithImage:StretchedPicture(@"header", 2, 1, 2, 1)];
        background.frame = self.bounds;
        background.autoresizingMask =
            UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:background];
        UILabel *label = MakeLabel(CGRectMake(10, 0, 300, 21), TABold(14), TAInk, TALift, 1);
        label.text = title;
        [self addSubview:label];
    }
    return self;
}
@end
