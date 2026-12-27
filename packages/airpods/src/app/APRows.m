#import "APRows.h"
#import "APResources.h"
#import <objc/message.h>

@implementation PSSpecifier {
    NSMutableDictionary *_properties;
    SEL _setter, _getter;
}

+ (id)preferenceSpecifierNamed:(NSString *)name
                        target:(id)target
                           set:(SEL)setter
                           get:(SEL)getter
                        detail:(Class)detailClass
                          cell:(int)cellType
                          edit:(Class)editClass {
    PSSpecifier *row = [self new];
    row->_properties = [NSMutableDictionary dictionary];
    row->_name = [name copy];
    row->_target = target;
    row->_setter = setter;
    row->_getter = getter;
    row->_detailClass = detailClass;
    row->_cellType = cellType;
    return row;
}

- (NSString *)identifier {
    return _properties[@"id"];
}

- (void)setProperty:(id)value forKey:(NSString *)key {
    [_properties setValue:value forKey:key];
}

- (id)propertyForKey:(NSString *)key {
    return _properties[key];
}

- (void)setValues:(NSArray *)values titles:(NSArray *)titles {
    _values = [values copy];
    _titles = [titles copy];
}

- (id)value {
    if (!_getter) return nil;
    return ((id (*)(id, SEL, id))objc_msgSend)(_target, _getter, self);
}

- (void)changeValue:(id)value {
    ((void (*)(id, SEL, id, id))objc_msgSend)(_target, _setter, value, self);
}

@end

// ---- cells ----

@interface PSTableCell () <UITextFieldDelegate>
@property (nonatomic, strong) PSSpecifier *row;
- (void)update;
@end

@implementation PSTableCell {
    UISwitch *_switch;
    UITextField *_field;
}

- (id)initWithStyle:(int)style reuseIdentifier:(NSString *)identifier specifier:(PSSpecifier *)row {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    _row = row;
    BOOL opensPage = row.cellType == PSLinkCell || row.cellType == PSLinkListCell;
    BOOL isButton = row.cellType == PSButtonCell;
    self.selectionStyle = opensPage || isButton ? UITableViewCellSelectionStyleBlue
                                                : UITableViewCellSelectionStyleNone;
    if (opensPage) self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    if (isButton) self.textLabel.textAlignment = NSTextAlignmentCenter;
    if (row.cellType == PSSwitchCell) {
        _switch = [UISwitch new];
        [_switch addTarget:self
                      action:@selector(didSwitch)
            forControlEvents:UIControlEventValueChanged];
        self.accessoryView = _switch;
    }
    if (row.cellType == PSEditTextCell) [self addField];
    return self;
}

- (void)addField {
    _field = [[UITextField alloc] initWithFrame:CGRectZero];
    _field.delegate = self;
    _field.returnKeyType = UIReturnKeyDone;
    _field.clearButtonMode = UITextFieldViewModeWhileEditing;
    _field.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    _field.textColor = [UIColor colorWithRed:.22 green:.33 blue:.53 alpha:1]; // as in Settings
    [self.contentView addSubview:_field];
}

- (void)update {
    self.textLabel.text = _row.name;
    id value = _row.value;
    if (_switch) {
        [_switch setOn:[value boolValue] animated:self.window != nil];
    } else if (_field) {
        if (!_field.isEditing) _field.text = value;
    } else if (_row.values) {
        NSUInteger index = [_row.values indexOfObject:value ?: @""];
        self.detailTextLabel.text = index == NSNotFound ? nil : _row.titles[index];
    } else {
        self.detailTextLabel.text = value;
    }
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!_field) return;
    CGSize size = self.contentView.bounds.size;
    CGFloat left = CGRectGetMaxX(self.textLabel.frame) + 14;
    _field.frame = CGRectMake(left, 0, size.width - left - 8, size.height);
}

- (void)didSwitch {
    [_row changeValue:@(_switch.on)];
}

- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}

- (void)textFieldDidEndEditing:(UITextField *)field {
    [_row changeValue:field.text ?: @""];
}

@end

// ---- a page ----

@interface APSection : NSObject
@property (nonatomic, strong) PSSpecifier *group;
@property (nonatomic, strong) NSMutableArray *rows;
@end

@implementation APSection
@end

@interface PSListController () <UITableViewDataSource, UITableViewDelegate>
@end

@implementation PSListController {
    UITableView *_table;
    NSArray *_sections;
    NSMapTable *_cells; // row -> its cell. A page has only some rows, so keep all cells.
}

- (void)loadView {
    _table = [[UITableView alloc] initWithFrame:CGRectMake(0, 0, 320, 367)
                                          style:UITableViewStyleGrouped];
    _table.dataSource = self;
    _table.delegate = self;
    self.view = _table;
    [self makeSections];
}

- (UITableView *)table {
    return _table;
}

- (NSArray *)specifiers {
    return _specifiers;
}

- (void)makeSections {
    NSMutableArray *sections = [NSMutableArray array];
    for (PSSpecifier *row in self.specifiers) {
        if (row.cellType == PSGroupCell || !sections.count) {
            APSection *section = [APSection new];
            section.rows = [NSMutableArray array];
            [sections addObject:section];
        }
        APSection *section = sections.lastObject;
        if (row.cellType == PSGroupCell) {
            section.group = row;
        } else {
            [section.rows addObject:row];
        }
    }
    _sections = sections;
}

- (PSSpecifier *)rowAt:(NSIndexPath *)path {
    return [_sections[path.section] rows][path.row];
}

- (PSSpecifier *)specifierForID:(NSString *)identifier {
    for (PSSpecifier *row in _specifiers)
        if ([row.identifier isEqual:identifier]) return row;
    return nil;
}

- (void)reloadSpecifiers {
    _specifiers = nil;
    _cells = nil;
    [self makeSections];
    [_table reloadData];
}

- (void)reloadSpecifier:(PSSpecifier *)row {
    [[_cells objectForKey:row] update];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    for (PSTableCell *cell in _cells.objectEnumerator)
        [cell update]; // a page below this one can change a value
    NSIndexPath *selected = _table.indexPathForSelectedRow;
    if (selected) [_table deselectRowAtIndexPath:selected animated:animated];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [_table flashScrollIndicators];
}

// ---- rows that come and go. They must be complete groups. ----

- (void)insertContiguousSpecifiers:(NSArray *)rows
                    afterSpecifier:(PSSpecifier *)row
                          animated:(BOOL)animated {
    NSMutableArray *all = [_specifiers mutableCopy];
    NSRange range = NSMakeRange([all indexOfObject:row] + 1, rows.count);
    [all insertObjects:rows atIndexes:[NSIndexSet indexSetWithIndexesInRange:range]];
    _specifiers = all;
    [self makeSections];
    [_table insertSections:[self sectionsOf:rows] withRowAnimation:UITableViewRowAnimationFade];
}

- (void)removeContiguousSpecifiers:(NSArray *)rows animated:(BOOL)animated {
    NSIndexSet *sections = [self sectionsOf:rows];
    NSMutableArray *all = [_specifiers mutableCopy];
    [all removeObjectsInArray:rows];
    _specifiers = all;
    [self makeSections];
    [_table deleteSections:sections withRowAnimation:UITableViewRowAnimationFade];
}

- (NSIndexSet *)sectionsOf:(NSArray *)rows {
    return
        [_sections indexesOfObjectsPassingTest:^BOOL(APSection *section, NSUInteger i, BOOL *stop) {
            return [rows containsObject:section.group];
        }];
}

// ---- the table ----

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return _sections.count;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return [_sections[section] rows].count;
}

- (NSString *)tableView:(UITableView *)table titleForHeaderInSection:(NSInteger)section {
    return [[_sections[section] group] name];
}

- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    return [[_sections[section] group] propertyForKey:@"footerText"];
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    return [[[self rowAt:path] propertyForKey:@"height"] floatValue] ?: 44;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    PSSpecifier *row = [self rowAt:path];
    PSTableCell *cell = [_cells objectForKey:row];
    if (cell) return cell;
    Class kind = [row propertyForKey:@"cellClass"] ?: [PSTableCell class];
    BOOL isButton = row.cellType == PSButtonCell; // only this style can center its text
    cell = [[kind alloc]
          initWithStyle:isButton ? UITableViewCellStyleDefault : UITableViewCellStyleValue1
        reuseIdentifier:nil
              specifier:row];
    [cell update];
    if (!_cells) _cells = [NSMapTable strongToStrongObjectsMapTable];
    [_cells setObject:cell forKey:row];
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    PSSpecifier *row = [self rowAt:path];
    if (row.cellType == PSButtonCell) {
        [table deselectRowAtIndexPath:path animated:YES];
        [row.target performSelector:row.buttonAction];
    } else if (row.detailClass) {
        UIViewController *page = [row.detailClass new];
        if ([page isKindOfClass:[PSListItemsController class]])
            [(PSListItemsController *)page setRow:row];
        page.title = page.title ?: row.name;
        [self.navigationController pushViewController:page animated:YES];
    }
}

@end

// ---- a list of choices ----

@implementation PSListItemsController

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return 1;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _row.values.count;
}

- (NSString *)tableView:(UITableView *)table titleForHeaderInSection:(NSInteger)section {
    return nil;
}

- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    return nil;
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    return 44;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell =
        [table dequeueReusableCellWithIdentifier:@"choice"]
            ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                      reuseIdentifier:@"choice"];
    cell.textLabel.text = _row.titles[path.row];
    [self markCell:cell isSelected:[_row.values[path.row] isEqual:_row.value]];
    return cell;
}

- (void)markCell:(UITableViewCell *)cell isSelected:(BOOL)isSelected {
    cell.accessoryType =
        isSelected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    // The dark blue of selected choices in Settings
    cell.textLabel.textColor =
        isSelected ? [UIColor colorWithRed:.22 green:.33 blue:.53 alpha:1] : [UIColor blackColor];
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    [_row changeValue:_row.values[path.row]];
    for (NSIndexPath *visible in table.indexPathsForVisibleRows)
        [self markCell:[table cellForRowAtIndexPath:visible] isSelected:visible.row == path.row];
}

@end
