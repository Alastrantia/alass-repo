// The songs of one artist, with the Shuffle row on top.
#import "TARows.h"

@implementation TATrackListVC {
    NSArray * (^_loadTracks)(void);
    NSArray *_tracks;
    NSString *_source;
}

- (instancetype)initWithTitle:(NSString *)title
                       tracks:(NSArray * (^)(void))tracks
                       source:(NSString *)source {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        self.title = title;
        _loadTracks = [tracks copy];
        _source = source;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _tracks = _loadTracks();
    [self makeTable];
}

- (void)libraryChanged {
    _tracks = _loadTracks();
    [self.table reloadData];
    if (!_tracks.count) [self.navigationController popViewControllerAnimated:YES];
}

// Row 0 is Shuffle. The songs start at row 1.
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return _tracks.count + 1;
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    return path.row ? TARowHeight : 44;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    if (!path.row) return TAShuffleRow(table);
    TATrackRow *row = TADequeueTrackRow(table);
    __weak TATrackListVC *me = self;
    row.onHold = ^(TATrack *track) { [me menuFor:track from:nil done:nil]; };
    [row setTrack:_tracks[path.row - 1] accessory:NO];
    return row;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    if (path.row)
        [[TAPlayer shared] play:_tracks from:path.row - 1 source:_source];
    else
        [[TAPlayer shared] playShuffled:_tracks source:_source];
    TAOpenNowPlaying();
}

- (BOOL)tableView:(UITableView *)table canEditRowAtIndexPath:(NSIndexPath *)path {
    return path.row > 0;
}

- (void)tableView:(UITableView *)table
    commitEditingStyle:(UITableViewCellEditingStyle)style
     forRowAtIndexPath:(NSIndexPath *)path {
    [[TALibrary shared] remove:_tracks[path.row - 1]];
}
@end
