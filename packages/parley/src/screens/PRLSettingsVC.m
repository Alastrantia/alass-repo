#import "PRLSettingsVC.h"
#import "PRLCore.h"
#import "PRLKeyVC.h"
#import "PRLModel.h"
#import "PRLModelSheet.h"
#import "PRLSettings.h"
#import "PRLTextVC.h"

@interface PRLSettingsVC () <UITableViewDataSource, UITableViewDelegate>
@end

// The rows, from the top. Each section has its own list.
typedef enum {
    RowModel,
    RowSearch,
    RowInstructions,
    RowTextSize,
    RowKey,
    RowMonth,
    RowLastMonth,
    RowVersion
} Row;

@implementation PRLSettingsVC {
    UITableView *_table;
    NSArray *_sections;          // of arrays with rows
    NSMutableDictionary *_cells; // Row -> UITableViewCell
}

+ (PRLSettingsVC *)shared {
    static PRLSettingsVC *shared;
    if (!shared) shared = [self new];
    return shared;
}

- (id)init {
    if ((self = [super init])) {
        self.title = Tr(@"Settings");
        _cells = [NSMutableDictionary dictionary];
        _sections = @[
            @[ @(RowModel), @(RowSearch), @(RowInstructions) ], @[ @(RowTextSize) ],
            @[ @(RowKey), @(RowMonth), @(RowLastMonth) ], @[ @(RowVersion) ]
        ];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleGrouped];
    _table.backgroundColor = [UIColor clearColor];
    _table.backgroundView = nil;
    _table.rowHeight = 44;
    _table.separatorColor = RGBColor(0xd9c8ac);
    _table.dataSource = self;
    _table.delegate = self;
    [self.view addSubview:_table];
    [self addTornEdge];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    NSIndexPath *selected = _table.indexPathForSelectedRow;
    [_table reloadData]; // a screen that closes now can have changed a value
    if (selected) {
        [_table selectRowAtIndexPath:selected
                            animated:NO
                      scrollPosition:UITableViewScrollPositionNone];
        [_table deselectRowAtIndexPath:selected animated:animated];
    }
}

// ---- the list ----

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return _sections.count;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return [_sections[section] count];
}

static UILabel *SectionLabel(NSString *text, UIFont *font, CGFloat y, CGFloat height) {
    UILabel *label = PRLPaperLabel(CGRectMake(20, y, 280, height), font, PRLFadedInk);
    label.numberOfLines = 0;
    label.text = text;
    return label;
}

- (NSString *)noteOfSection:(NSInteger)section {
    if (section == 0)
        return Tr(@"The model and the search are for new chats. You can change the model of a chat "
                  @"at the top of its screen.");
    if (section == 2)
        return Tr(@"The app calculates the cost from the prices of the API. The Console shows the "
                  @"exact cost.");
    return nil;
}

- (CGFloat)heightOfNote:(NSInteger)section {
    NSString *note = [self noteOfSection:section];
    return note ? ceilf([SectionLabel(note, PRLFont(13), 0, 0) sizeThatFits:CGSizeMake(280, 200)]
                            .height)
                : 0;
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    return section ? 10 : 20;
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    return [UIView new];
}

- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    return [self heightOfNote:section] + 14;
}

- (UIView *)tableView:(UITableView *)table viewForFooterInSection:(NSInteger)section {
    UIView *view = [UIView new];
    NSString *note = [self noteOfSection:section];
    if (note) [view addSubview:SectionLabel(note, PRLFont(13), 7, [self heightOfNote:section])];
    return view;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    Row row = [_sections[path.section][path.row] intValue];
    UITableViewCell *cell = [self cellOfRow:row];
    cell.detailTextLabel.text = [self valueOfRow:row];
    return cell;
}

// Each row has one cell, which stays. Switches and buttons need much time on an iPhone 4.
- (UITableViewCell *)cellOfRow:(Row)row {
    if (_cells[@(row)]) return _cells[@(row)];
    NSString *titles[] = {
        [RowModel] = Tr(@"Model"),
        [RowSearch] = Tr(@"Search the Web"),
        [RowInstructions] = Tr(@"Instructions"),
        [RowTextSize] = Tr(@"Text Size"),
        [RowKey] = Tr(@"API Key"),
        [RowMonth] = Tr(@"This Month"),
        [RowLastMonth] = Tr(@"Last Month"),
        [RowVersion] = Tr(@"Version"),
    };
    BOOL opensScreen = row == RowModel || row == RowInstructions || row == RowKey;
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                                   reuseIdentifier:nil];
    cell.backgroundColor = RGBColor(0xfffaf0);
    cell.textLabel.text = titles[row];
    cell.textLabel.font = PRLBoldFont(16);
    cell.textLabel.textColor = PRLInk;
    cell.textLabel.backgroundColor = cell.detailTextLabel.backgroundColor = [UIColor clearColor];
    cell.detailTextLabel.font = PRLFont(16);
    cell.detailTextLabel.textColor = PRLRust;
    cell.selectionStyle =
        opensScreen ? UITableViewCellSelectionStyleGray : UITableViewCellSelectionStyleNone;
    if (opensScreen) cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    if (row == RowSearch) cell.accessoryView = [self searchSwitch];
    if (row == RowTextSize) cell.accessoryView = [self textSizeButtons];
    _cells[@(row)] = cell;
    return cell;
}

- (NSString *)valueOfRow:(Row)row {
    NSString *instructions = [PRLSettings instructions];
    switch (row) {
    case RowModel:
        return [NSString stringWithFormat:@"%@, %@",
                                          [PRLModel modelWithIdentifier:[PRLSettings model]].name,
                                          PRLEffortName([PRLSettings effort])];
    case RowInstructions:
        return instructions.length ? PRLStart(instructions, 24) : Tr(@"None");
    case RowKey:
        return [PRLSettings key] ? [self endOfKey] : Tr(@"None");
    case RowMonth:
        return PRLCostText([PRLSettings costThisMonth]);
    case RowLastMonth:
        return PRLCostText([PRLSettings costLastMonth]);
    case RowVersion:
        return [NSBundle mainBundle].infoDictionary[@"CFBundleShortVersionString"];
    default:
        return nil; // the row has a switch or buttons
    }
}

- (void)prepare {
    if (_cells.count > RowVersion) return;
    [self cellOfRow:(Row)_cells.count];
    [self performSelector:@selector(prepare) withObject:nil afterDelay:.2];
}

- (NSString *)endOfKey {
    NSString *key = [PRLSettings key];
    return [@"…" stringByAppendingString:[key substringFromIndex:key.length - MIN(4, key.length)]];
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    switch ([_sections[path.section][path.row] intValue]) {
    case RowModel:
        [self selectModel];
        break;
    case RowInstructions:
        [self editInstructions];
        break;
    case RowKey:
        [self.navigationController pushViewController:[PRLKeyVC new] animated:YES];
        break;
    }
}

// ---- change a value ----

- (UISwitch *)searchSwitch {
    UISwitch *control = [UISwitch new];
    control.onTintColor = RGBColor(0xb5562f);
    control.on = [PRLSettings usesSearch];
    control.accessibilityLabel = Tr(@"Search the Web");
    [control addTarget:self
                  action:@selector(searchDidChange:)
        forControlEvents:UIControlEventValueChanged];
    return control;
}

- (void)searchDidChange:(UISwitch *)control {
    [PRLSettings setUsesSearch:control.on];
}

- (UISegmentedControl *)textSizeButtons {
    UISegmentedControl *control =
        [[UISegmentedControl alloc] initWithItems:@[ Tr(@"Small"), Tr(@"Normal"), Tr(@"Large") ]];
    control.segmentedControlStyle = UISegmentedControlStyleBar;
    control.tintColor = RGBColor(0xb5562f);
    control.frame = CGRectMake(0, 0, 180, 30);
    control.selectedSegmentIndex = [PRLSettings textSize];
    [control addTarget:self
                  action:@selector(textSizeDidChange:)
        forControlEvents:UIControlEventValueChanged];
    return control;
}

- (void)textSizeDidChange:(UISegmentedControl *)control {
    [PRLSettings setTextSize:(int)control.selectedSegmentIndex];
}

- (void)selectModel {
    [PRLModelSheet showIn:self.navigationController.view
                    model:[PRLSettings model]
                   effort:[PRLSettings effort]
                     cost:-1
                     done:^(NSString *model, NSString *effort) {
                         [PRLSettings setModel:model effort:effort];
                         [_table reloadData];
                     }];
    [_table deselectRowAtIndexPath:_table.indexPathForSelectedRow animated:YES];
}

- (void)editInstructions {
    PRLTextVC *screen =
        [[PRLTextVC alloc] initWithTitle:Tr(@"Instructions")
                                    text:[PRLSettings instructions]
                                    done:^(NSString *text) { [PRLSettings setInstructions:text]; }];
    screen.hint = Tr(@"What must Claude know in each new chat? For example: your name, or how long "
                     @"the answers must be.");
    [self.navigationController pushViewController:screen animated:YES];
}

@end
