// Settings: equalizer, sleep timer, the switches, downloads and the cache.
#import "TAScreens.h"
#import "TAPickVC.h"

enum { kSoundSection, kStorageSection, kSectionCount };
enum { kEqualizerRow, kSleepRow, kFirstSwitchRow, kSoundRowCount = 5 };
enum { kAutoDownloadRow, kDownloadedRow, kCacheRow, kStorageRowCount };

static const NSInteger kSoundCheckSwitch = 2;     // tag of the first switch: section 0, row 2
static const NSInteger kAutoDownloadSwitch = 10;  // tag: section 1, row 0
static const NSTimeInterval kReloadInterval = 10; // for the sleep timer and the downloads

// The keys of the switches in the sound section, in row order.
static NSString *const kSwitchKeys[] = {@"soundCheck", @"autoplay", @"vinylStop"};

static NSString *SizeText(unsigned long long bytes) {
    return bytes > 1000000000ull ? [NSString stringWithFormat:@"%.1f GB", bytes / 1e9]
                                 : [NSString stringWithFormat:@"%d MB", (int)(bytes / 1000000)];
}

@implementation TASettingsVC {
    unsigned long long _used, _cache; // bytes of the downloads and of the cache
    NSTimer *_reloadTimer;
}

- (void)viewDidLoad {
    self.title = Tr(@"Settings");
    [super viewDidLoad];
    self.table = TAMakeGroupedTable(self);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self loadSizes];
    [self.table reloadData];
    _reloadTimer = [NSTimer scheduledTimerWithTimeInterval:kReloadInterval
                                                    target:self.table
                                                  selector:@selector(reloadData)
                                                  userInfo:nil
                                                   repeats:YES];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_reloadTimer invalidate];
    _reloadTimer = nil;
}

// To count the files takes time, so do it in the background.
- (void)loadSizes {
    TABackground(^{
        unsigned long long used = [TADownloads bytesUsed], cache = [TADownloads cacheBytes];
        TAMain(^{
            _used = used;
            _cache = cache;
            [self.table reloadData];
        });
    });
}

// TAVC reloads or refreshes the table on these events. This table does not show songs.
- (void)playerChanged {
}

- (void)libraryChanged {
}

#pragma mark - table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return kSectionCount;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return section ? kStorageRowCount : kSoundRowCount;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"s"]
                                ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                                          reuseIdentifier:@"s"];
    // A cell is used again, so set all properties that a row can change.
    cell.textLabel.font = TABold(16);
    cell.detailTextLabel.font = TAFont(15);
    cell.detailTextLabel.textColor = TAInk2;
    cell.backgroundColor = RGBColor(0xf5f6f7);
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.detailTextLabel.text = nil;
    cell.selectionStyle = UITableViewCellSelectionStyleGray;
    cell.textLabel.textColor = TAInk;
    NSString *switchKey = nil;
    if (path.section == kSoundSection)
        switchKey = [self fillSoundCell:cell row:path.row];
    else if (path.section == kStorageSection)
        switchKey = [self fillStorageCell:cell row:path.row];
    if (switchKey) [self addSwitch:switchKey toCell:cell tag:path.section * 10 + path.row];
    return cell;
}

// Returns the preference key if the row has a switch.
- (NSString *)fillSoundCell:(UITableViewCell *)cell row:(NSInteger)row {
    TAPlayer *player = [TAPlayer shared];
    if (row == kEqualizerRow) {
        cell.textLabel.text = Tr(@"Equalizer");
        NSArray *names = [TAEngine eqNames];
        int preset = player.engine.eqPreset;
        cell.detailTextLabel.text =
            preset > 1 && preset < (int)names.count ? Tr(names[preset]) : Tr(@"Off");
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (row == kSleepRow) {
        cell.textLabel.text = Tr(@"Sleep Timer");
        cell.detailTextLabel.text =
            player.sleepAfterSong ? Tr(@"After this song")
            : player.sleepAt
                ? [NSString stringWithFormat:Tr(@"%d min left"),
                                             (int)ceil(player.sleepAt.timeIntervalSinceNow / 60)]
                : Tr(@"Off");
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else {
        cell.textLabel.text =
            @[ Tr(@"Sound Check"), Tr(@"Play Similar Songs"),
               Tr(@"Vinyl Stop on Pause") ][row - kFirstSwitchRow];
        return kSwitchKeys[row - kFirstSwitchRow];
    }
    return nil;
}

- (NSString *)fillStorageCell:(UITableViewCell *)cell row:(NSInteger)row {
    if (row == kAutoDownloadRow) {
        cell.textLabel.text = Tr(@"Download Added Songs");
        return @"autoDownload";
    }
    if (row == kDownloadedRow) {
        int downloaded = 0;
        for (TATrack *track in [TALibrary shared].songs)
            downloaded += track.downloaded;
        cell.textLabel.text = Tr(@"Downloaded");
        int pending = [TADownloads shared].pending;
        cell.detailTextLabel.text =
            pending ? [NSString stringWithFormat:Tr(@"%d of %d"), downloaded, downloaded + pending]
                    : [NSString stringWithFormat:Tr(@"%d songs, %@"), downloaded, SizeText(_used)];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        cell.textLabel.text = Tr(@"Empty Cache");
        cell.detailTextLabel.text = SizeText(_cache);
    }
    return nil;
}

- (void)addSwitch:(NSString *)key toCell:(UITableViewCell *)cell tag:(NSInteger)tag {
    UISwitch *toggle = [[UISwitch alloc] init];
    toggle.onTintColor = RGBColor(0xf39a1b); // amber
    toggle.on = TAPref(key);
    toggle.tag = tag;
    [toggle addTarget:self action:@selector(flip:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = toggle;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
}

#pragma mark - actions

- (void)flip:(UISwitch *)toggle {
    if (toggle.tag == kAutoDownloadSwitch) {
        TASetPref(@"autoDownload", toggle.on);
        if (toggle.on) [self offerToDownloadAll];
        return;
    }
    TASetPref(kSwitchKeys[toggle.tag - kSoundCheckSwitch], toggle.on);
    if (toggle.tag == kSoundCheckSwitch) [TAPlayer shared].engine.normalize = toggle.on;
}

- (void)offerToDownloadAll {
    NSMutableArray *missing = [NSMutableArray array];
    for (TATrack *track in [TALibrary shared].songs)
        if (!track.downloaded) [missing addObject:track];
    if (missing.count)
        AskForOK(Tr(@"Download Everything?"),
                 [NSString stringWithFormat:Tr(@"%d songs are not on this iPhone yet."),
                                            (int)missing.count],
                 Tr(@"Download"), ^{ [[TADownloads shared] download:missing]; });
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (path.section == kSoundSection && path.row == kEqualizerRow) [self pickEqualizer];
    if (path.section == kSoundSection && path.row == kSleepRow) [self pickSleepTimer];
    if (path.section == kStorageSection && path.row == kCacheRow) [self confirmEmptyCache];
}

- (void)pickEqualizer {
    TAPlayer *player = [TAPlayer shared];
    NSMutableArray *names = [NSMutableArray array], *presets = [NSMutableArray array];
    __block NSInteger selected = 0;
    int current = player.engine.eqPreset;
    // The list of the audio unit starts with "Disabled". "Off" does the same, so leave it out.
    [[TAEngine eqNames] enumerateObjectsUsingBlock:^(NSString *name, NSUInteger i, BOOL *stop) {
        if ([name isEqualToString:@"Disabled"]) return;
        if ((int)i == current) selected = names.count;
        [names addObject:Tr(name)];
        [presets addObject:@(i)];
    }];
    TAPickVC *picker = [[TAPickVC alloc]
        initWithTitle:Tr(@"Equalizer")
                items:names
             selected:selected
                 note:nil
                 pick:^(NSInteger i) {
                     player.engine.eqPreset = [presets[i] intValue];
                     [[NSUserDefaults standardUserDefaults] setInteger:[presets[i] intValue]
                                                                forKey:@"eq"];
                 }];
    [self.navigationController pushViewController:picker animated:YES];
}

- (void)pickSleepTimer {
    TAPlayer *player = [TAPlayer shared];
    // For each item: minutes, 0 = off, -1 = after this song.
    static const int minutes[] = {0, -1, 15, 30, 45, 60, 90};
    TAPickVC *picker = [[TAPickVC alloc]
        initWithTitle:Tr(@"Sleep Timer")
                items:@[
                    Tr(@"Off"), Tr(@"After this song"), Tr(@"15 minutes"), Tr(@"30 minutes"),
                    Tr(@"45 minutes"), Tr(@"1 hour"), Tr(@"90 minutes")
                ]
             selected:player.sleepAfterSong ? 1
                      : player.sleepAt      ? -1
                                            : 0 // a timer that runs has no check mark
                 note:nil
                 pick:^(NSInteger i) {
                     [player sleepIn:minutes[i] > 0 ? minutes[i] * 60 : 0 afterSong:minutes[i] < 0];
                 }];
    [self.navigationController pushViewController:picker animated:YES];
}

- (void)confirmEmptyCache {
    AskForOK(Tr(@"Empty Cache?"), Tr(@"Downloaded songs stay."), Tr(@"Empty"), ^{
        TABackground(^{
            [TADownloads clearCache];
            TAMain(^{ [self loadSizes]; });
        });
    });
}
@end
