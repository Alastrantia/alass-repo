// The Mixtapes tab: a row to make a tape, your tapes, then the tapes that the app fills.
#import "TARows.h"

enum { kNewSection, kMineSection, kSmartSection, kSectionCount };

@implementation TAMixtapesVC {
    NSArray *_smartTapes;
}

- (void)viewDidLoad {
    self.title = Tr(@"Mixtapes");
    [super viewDidLoad];
    UITableView *table = [self makeTable];
    table.rowHeight = 60;
    _smartTapes = [self filledSmartTapes];
}

- (void)edit {
    [self.table setEditing:!self.table.editing animated:YES];
    [self updateEditKey];
}

// Without a tape there is nothing to edit, but there is something to explain.
- (void)updateEditKey {
    BOOL any = self.myTapes.count > 0;
    if (!any && self.table.editing) [self.table setEditing:NO animated:NO];
    BOOL on = self.table.editing;
    self.navigationItem.leftBarButtonItem =
        any ? TABarKey(on ? Tr(@"Done") : Tr(@"Edit"), on ? TAKeyDone : TAKeyPlain, self,
                       @selector(edit))
            : nil;
    UILabel *hint = nil;
    if (!any) {
        hint = MakeLabel(CGRectMake(0, 0, 320, 84), TAFont(15), TAInk2, TALift, 1);
        hint.numberOfLines = 2;
        hint.textAlignment = NSTextAlignmentCenter;
        hint.text = Tr(@"Name a tape, then hold any song\nto record it.");
    }
    self.table.tableFooterView = hint;
}

// The smart tapes that have songs.
- (NSArray *)filledSmartTapes {
    NSMutableArray *tapes = [NSMutableArray array];
    for (TAPlaylist *playlist in [TALibrary shared].smartPlaylists)
        if (playlist.vids.count) [tapes addObject:playlist];
    return tapes;
}

- (NSArray *)myTapes {
    return [TALibrary shared].playlists;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _smartTapes = [self filledSmartTapes];
    [self.table reloadData];
    [self updateEditKey];
}

- (void)libraryChanged {
    if (self.table.editing) return; // a reload stops the edit that you are in
    _smartTapes = [self filledSmartTapes];
    [self.table reloadData];
    [self updateEditKey];
}

#pragma mark - table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return kSectionCount;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return section == kNewSection    ? 1
           : section == kMineSection ? self.myTapes.count
                                     : _smartTapes.count;
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    return path.section ? 60 : 44;
}

- (TAPlaylist *)tapeAtIndexPath:(NSIndexPath *)path {
    return (path.section == kMineSection ? self.myTapes : _smartTapes)[path.row];
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section) return TATapeRow(table, [self tapeAtIndexPath:path]);
    return TANewMixtapeRow(table);
}

- (void)tableView:(UITableView *)table
      willDisplayCell:(UITableViewCell *)cell
    forRowAtIndexPath:(NSIndexPath *)path {
    cell.backgroundColor = TASilver;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    if (path.section) {
        [self.navigationController
            pushViewController:[[TAMixtapeVC alloc] initWithPlaylist:[self tapeAtIndexPath:path]]
                      animated:YES];
        return;
    }
    [table deselectRowAtIndexPath:path animated:YES];
    TAAskForNewMixtape(nil);
}

// Only your own tapes can move or go away.
- (BOOL)tableView:(UITableView *)table canEditRowAtIndexPath:(NSIndexPath *)path {
    return path.section == kMineSection;
}

- (BOOL)tableView:(UITableView *)table canMoveRowAtIndexPath:(NSIndexPath *)path {
    return path.section == kMineSection;
}

// A tape that you drag out of your section goes to the start or end of it.
- (NSIndexPath *)tableView:(UITableView *)table
    targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)from
                         toProposedIndexPath:(NSIndexPath *)to {
    return to.section == kMineSection
               ? to
               : [NSIndexPath indexPathForRow:to.section ? self.myTapes.count - 1 : 0
                                    inSection:kMineSection];
}

- (void)tableView:(UITableView *)table
    moveRowAtIndexPath:(NSIndexPath *)from
           toIndexPath:(NSIndexPath *)to {
    [[TALibrary shared] movePlaylist:from.row to:to.row];
}

- (void)tableView:(UITableView *)table
    commitEditingStyle:(UITableViewCellEditingStyle)style
     forRowAtIndexPath:(NSIndexPath *)path {
    [[TALibrary shared] removePlaylist:self.myTapes[path.row]];
    [table reloadData];
    TAMain(^{ [self updateEditKey]; });
}
@end
