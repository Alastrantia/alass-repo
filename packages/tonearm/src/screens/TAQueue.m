// "Up Next": the back of the player, with the queue and the Shuffle, Repeat and Edit keys.
#import "TAQueue.h"
#import "TAPlayer.h"

@interface TAQueueRow : TARow
@end
@implementation TAQueueRow
- (void)layoutSubviews {
    [super layoutSubviews];
    self.textLabel.font = TABold(15); // smaller than the title of a normal row
}
@end

@implementation TAQueue {
    UITableView *_table;
    UIButton *_editButton, *_shuffleButton, *_repeatButton;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = TAPattern(@"linen");
        CGFloat width = frame.size.width;
        UILabel *title = MakeLabel(CGRectMake(12, 0, 120, 42), TABold(17), [UIColor whiteColor],
                                   [UIColor colorWithWhite:0 alpha:0.9], -1);
        title.text = Tr(@"Up Next");
        [self addSubview:title];
        _editButton = TAKey(Tr(@"Edit"), TAKeyDark, self, @selector(edit));
        CGFloat editX = width - 8 - _editButton.frame.size.width;
        _editButton.frame = CGRectMake(editX, 6, _editButton.frame.size.width, 31);
        [self addSubview:_editButton];
        _repeatButton =
            TAIcon(@"s-repeat", nil, CGRectMake(editX - 48, 0, 44, 42), self, @selector(repeat));
        _repeatButton.accessibilityLabel = Tr(@"Repeat");
        [self addSubview:_repeatButton];
        _shuffleButton =
            TAIcon(@"s-shuffle", nil, CGRectMake(editX - 92, 0, 44, 42), self, @selector(shuffle));
        _shuffleButton.accessibilityLabel = Tr(@"Shuffle");
        [self addSubview:_shuffleButton];
        _table =
            [[UITableView alloc] initWithFrame:CGRectMake(0, 42, width, frame.size.height - 42)];
        _table.autoresizingMask =
            UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _table.dataSource = self;
        _table.delegate = self;
        _table.rowHeight = 44;
        _table.separatorStyle = UITableViewCellSeparatorStyleNone;
        _table.backgroundColor = [UIColor clearColor];
        _table.indicatorStyle = UIScrollViewIndicatorStyleWhite;
        _table.allowsSelectionDuringEditing = NO;
        [self addSubview:_table];
    }
    return self;
}

- (void)repeat {
    TAPlayer *player = [TAPlayer shared];
    player.repeat = (TARepeat)((player.repeat + 1) % 3); // off, all, one
}

- (void)shuffle {
    [TAPlayer shared].shuffle = ![TAPlayer shared].shuffle;
}

- (void)edit {
    BOOL on = !_table.editing;
    [_table setEditing:on animated:YES];
    [_editButton setTitle:on ? Tr(@"Done") : Tr(@"Edit") forState:UIControlStateNormal];
}

- (void)reload {
    TAPlayer *player = [TAPlayer shared];
    [_shuffleButton setImage:Picture(player.shuffle ? @"s-shuffle-on" : @"s-shuffle")
                    forState:UIControlStateNormal];
    [_repeatButton setImage:Picture(player.repeat == TARepeatOff   ? @"s-repeat"
                                    : player.repeat == TARepeatAll ? @"s-repeat-on"
                                                                   : @"s-repeat1-on")
                   forState:UIControlStateNormal];
    if (!_table.editing) [_table reloadData]; // a reload stops the edit that you are in
}

// Puts the current song at the top of the list.
- (void)showCurrent {
    TAPlayer *player = [TAPlayer shared];
    CGFloat end = player.queue.count * _table.rowHeight - _table.bounds.size.height;
    CGFloat top = MIN(player.index * _table.rowHeight, end);
    _table.contentOffset = CGPointMake(0, MAX(0, top));
}

#pragma mark - table

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return [TAPlayer shared].queue.count;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    TAQueueRow *row = [table dequeueReusableCellWithIdentifier:@"q"];
    if (!row) {
        row = [[TAQueueRow alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"q"];
        row.textLabel.textColor = [UIColor whiteColor];
        row.detailTextLabel.font = TAFont(12);
        row.detailTextLabel.textColor = RGBColor(0xa9abb0);
        row.dark = YES;
    }
    TATrack *track = [TAPlayer shared].queue[path.row];
    NSInteger current = [TAPlayer shared].index;
    NSString *artist;
    row.textLabel.text = TAShown(track, &artist);
    row.detailTextLabel.text = artist;
    BOOL played = path.row < current;
    row.textLabel.alpha = row.detailTextLabel.alpha = played ? 0.4 : 1;
    row.textLabel.textColor =
        path.row == current ? RGBColor(0xffb640) : [UIColor whiteColor]; // amber
    row.accessoryView =
        path.row == current ? [[UIImageView alloc] initWithImage:Picture(@"playing")] : nil;
    return row;
}

// iOS 6 gives the colour of the cell to its labels, so set the labels to clear here.
- (void)tableView:(UITableView *)table
      willDisplayCell:(UITableViewCell *)cell
    forRowAtIndexPath:(NSIndexPath *)path {
    cell.backgroundColor = [UIColor colorWithWhite:0 alpha:path.row % 2 ? 0 : 0.22];
    cell.textLabel.backgroundColor = cell.detailTextLabel.backgroundColor = [UIColor clearColor];
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    [[TAPlayer shared] jump:path.row];
}

// Only the songs after the current one can move or go away.
- (BOOL)tableView:(UITableView *)table canEditRowAtIndexPath:(NSIndexPath *)path {
    return path.row > [TAPlayer shared].index;
}

- (BOOL)tableView:(UITableView *)table canMoveRowAtIndexPath:(NSIndexPath *)path {
    return path.row > [TAPlayer shared].index;
}

- (NSIndexPath *)tableView:(UITableView *)table
    targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)from
                         toProposedIndexPath:(NSIndexPath *)to {
    NSInteger first = [TAPlayer shared].index + 1;
    return to.row < first ? [NSIndexPath indexPathForRow:first inSection:0] : to;
}

- (void)tableView:(UITableView *)table
    moveRowAtIndexPath:(NSIndexPath *)from
           toIndexPath:(NSIndexPath *)to {
    [[TAPlayer shared] moveFrom:from.row to:to.row];
}

- (void)tableView:(UITableView *)table
    commitEditingStyle:(UITableViewCellEditingStyle)style
     forRowAtIndexPath:(NSIndexPath *)path {
    [[TAPlayer shared] removeAt:path.row];
    [table reloadData];
}
@end
