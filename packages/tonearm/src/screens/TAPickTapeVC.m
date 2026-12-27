// The sheet "Add to Mixtape": pick one of your tapes, or make a new one.
#import "TARows.h"

@interface TAPickTapeVC : TAVC
@property (nonatomic, strong) NSArray *tracksToAdd;
@end

@implementation TAPickTapeVC

- (void)viewDidLoad {
    self.title = Tr(@"Add to Mixtape");
    [super viewDidLoad];
    [self makeTable].rowHeight = 60;
    self.navigationItem.leftBarButtonItem = nil;
    self.navigationItem.rightBarButtonItem =
        TABarKey(Tr(@"Cancel"), TAKeyPlain, self, @selector(close));
}

- (void)close {
    [self.presentingViewController dismissViewControllerAnimated:YES completion:nil];
}

- (void)addToPlaylist:(TAPlaylist *)playlist {
    [[TALibrary shared] add:_tracksToAdd to:playlist];
    [self close];
    [TAToast show:[NSString stringWithFormat:Tr(@"Recorded on “%@”"), playlist.name]];
}

// Section 0 is the row for a new tape, section 1 has your tapes.
- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return 2;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return section ? [TALibrary shared].playlists.count : 1;
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    return path.section ? 60 : 44;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section) return TATapeRow(table, [TALibrary shared].playlists[path.row]);
    return TANewMixtapeRow(table);
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (path.section)
        [self addToPlaylist:[TALibrary shared].playlists[path.row]];
    else
        TAAskForNewMixtape(^(TAPlaylist *playlist) { [self addToPlaylist:playlist]; });
}
@end

void TAAddToMixtape(NSArray *tracks, UIViewController *from) {
    TAPickTapeVC *picker = [TAPickTapeVC new];
    picker.tracksToAdd = tracks;
    UINavigationController *navigation =
        [[UINavigationController alloc] initWithRootViewController:picker];
    [from presentViewController:navigation animated:YES completion:nil];
}
