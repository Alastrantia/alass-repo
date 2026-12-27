// The Albums tab: a record shelf with three sleeves on each board. A tap opens the album.
#import "TAScreens.h"

static const CGFloat kShelfHeight = 128;
static const NSUInteger kSleevesPerShelf = 3;

@interface TAShelfRow : UITableViewCell // one board of the shelf
@property (nonatomic, copy) void (^onTap)(NSInteger index);
- (void)showAlbums:(NSArray *)albums; // three or fewer
@end

@implementation TAShelfRow {
    NSMutableArray *_buttons, *_covers;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        UIImageView *board = [[UIImageView alloc] initWithImage:Picture(@"shelf")];
        board.frame = CGRectMake(0, 0, 320, kShelfHeight);
        [self.contentView addSubview:board];
        _buttons = [NSMutableArray array];
        _covers = [NSMutableArray array];
        for (int i = 0; i < kSleevesPerShelf; i++) {
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.frame = CGRectMake(12 + i * 103, 16, 90, 90);
            button.tag = i;
            [button addTarget:self
                          action:@selector(sleeveTapped:)
                forControlEvents:UIControlEventTouchUpInside];
            UIImageView *shadow = [[UIImageView alloc] initWithImage:Picture(@"sleeve-shadow")];
            shadow.frame = CGRectMake(-10, -7, 110, 110);
            [button addSubview:shadow];
            TACoverView *cover = [[TACoverView alloc] initWithFrame:button.bounds];
            [button addSubview:cover];
            UIImageView *gloss = [[UIImageView alloc] initWithImage:Picture(@"sleeve-gloss")];
            gloss.frame = button.bounds;
            [button addSubview:gloss];
            [self.contentView addSubview:button];
            [_buttons addObject:button];
            [_covers addObject:cover];
        }
    }
    return self;
}

- (void)sleeveTapped:(UIButton *)button {
    if (_onTap) _onTap(button.tag);
}

- (void)showAlbums:(NSArray *)albums {
    for (NSUInteger i = 0; i < kSleevesPerShelf; i++) {
        BOOL used = i < albums.count;
        [_buttons[i] setHidden:!used];
        if (used) {
            TAAlbum *album = albums[i];
            [_covers[i] setURL:album.cover vid:album.firstVid size:TACoverShelf];
            [_buttons[i] setAccessibilityLabel:album.title];
        }
    }
}
@end

@implementation TAShelfVC {
    NSArray *_albums;
    UIView *_hint; // shown on an empty shelf
}

- (void)viewDidLoad {
    self.title = Tr(@"Albums");
    [super viewDidLoad];
    UITableView *table = [self makeTable];
    table.rowHeight = kShelfHeight;
    table.backgroundColor = RGBColor(0x1c0f08); // dark wood
    table.showsVerticalScrollIndicator = YES;
    table.indicatorStyle = UIScrollViewIndicatorStyleWhite;
    // More boards above the first one, so that you see shelf when you pull down.
    for (int i = 1; i <= 3; i++) {
        UIImageView *board = [[UIImageView alloc] initWithImage:Picture(@"shelf")];
        board.frame = CGRectMake(0, -kShelfHeight * i, 320, kShelfHeight);
        [table addSubview:board];
    }
    _albums = [TALibrary shared].albums;
    UILabel *label = MakeLabel(CGRectMake(20, 148, 280, 80), TABold(15),
                               [UIColor colorWithRed:0.95 green:0.87 blue:0.76 alpha:0.9],
                               [UIColor colorWithWhite:0 alpha:0.8], -1);
    label.numberOfLines = 3;
    label.textAlignment = NSTextAlignmentCenter;
    label.text = Tr(@"Your shelf is empty.\nAlbums you add stand here.");
    _hint = label;
    [table addSubview:label];
    _hint.hidden = _albums.count > 0;
}

- (void)libraryChanged {
    _albums = [TALibrary shared].albums;
    _hint.hidden = _albums.count > 0;
    [self.table reloadData];
}

// Enough boards for all albums, and never fewer than the screen holds.
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    NSInteger filled =
        (NSInteger)(_albums.count + kSleevesPerShelf - 1) / (NSInteger)kSleevesPerShelf;
    return MAX(filled, (NSInteger)ceilf(self.view.bounds.size.height / kShelfHeight));
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    TAShelfRow *row = [table dequeueReusableCellWithIdentifier:@"s"]
                          ?: [[TAShelfRow alloc] initWithStyle:UITableViewCellStyleDefault
                                               reuseIdentifier:@"s"];
    NSUInteger first = path.row * kSleevesPerShelf;
    [row showAlbums:first < _albums.count
                        ? [_albums subarrayWithRange:NSMakeRange(first, MIN(kSleevesPerShelf,
                                                                            _albums.count - first))]
                        : @[]];
    __weak TAShelfVC *me = self;
    row.onTap = ^(NSInteger i) { [me openAlbumAtIndex:first + i]; };
    return row;
}

- (void)openAlbumAtIndex:(NSUInteger)index {
    if (index < _albums.count)
        [self.navigationController
            pushViewController:[[TAAlbumVC alloc] initWithAlbum:_albums[index] local:YES]
                      animated:YES];
}
@end
