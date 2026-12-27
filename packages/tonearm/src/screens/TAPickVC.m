// A list with a check mark, to select one value of a setting.
#import "TAPickVC.h"

UITableView *TAMakeGroupedTable(TAVC *owner) {
    UITableView *table = [[UITableView alloc] initWithFrame:owner.view.bounds
                                                      style:UITableViewStyleGrouped];
    table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    table.dataSource = owner;
    table.delegate = owner;
    table.backgroundView = nil; // without this the background colour does not show on iOS 6
    table.backgroundColor = TAPattern(@"linen-light");
    [owner.view addSubview:table];
    return table;
}

@implementation TAPickVC {
    NSArray *_items;
    NSInteger _selected;
    NSString *_note;
    void (^_pick)(NSInteger);
}

- (instancetype)initWithTitle:(NSString *)title
                        items:(NSArray *)items
                     selected:(NSInteger)selected
                         note:(NSString *)note
                         pick:(void (^)(NSInteger))pick {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        self.title = title;
        _items = items;
        _selected = selected;
        _note = note;
        _pick = [pick copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.table = TAMakeGroupedTable(self);
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _items.count;
}

- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    return _note;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell =
        [table dequeueReusableCellWithIdentifier:@"p"]
            ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                      reuseIdentifier:@"p"];
    cell.textLabel.text = _items[path.row];
    cell.textLabel.font = TABold(17);
    cell.backgroundColor = RGBColor(0xf5f6f7);
    cell.accessoryView =
        path.row == _selected ? [[UIImageView alloc] initWithImage:Picture(@"check-on")] : nil;
    cell.textLabel.textColor = path.row == _selected ? RGBColor(0xc86f00) : TAInk; // amber
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    _selected = path.row;
    [table deselectRowAtIndexPath:path animated:YES];
    [table reloadData];
    _pick(path.row);
}
@end
