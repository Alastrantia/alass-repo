// The table rows that more than one screen uses, and the text "12 songs, 47 minutes".
#import "TARows.h"

const NSInteger TARowCoverTag = 7;

NSString *TASummary(NSArray *tracks) {
    int seconds = 0;
    for (TATrack *track in tracks)
        seconds += track.duration;
    NSString *count = [NSString stringWithFormat:@"%d %@", (int)tracks.count,
                                                 tracks.count == 1 ? Tr(@"song") : Tr(@"songs")];
    if (seconds < 60) return count;
    return seconds < 3600 ? [count stringByAppendingFormat:Tr(@", %d min"), seconds / 60]
                          : [count stringByAppendingFormat:Tr(@", %d h %d min"), seconds / 3600,
                                                           seconds / 60 % 60];
}

TARow *TAShuffleRow(UITableView *table) {
    TARow *row = [table dequeueReusableCellWithIdentifier:@"shuffle"];
    if (!row) {
        row = [[TARow alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"shuffle"];
        row.textLabel.text = Tr(@"Shuffle");
        UIImageView *icon = [[UIImageView alloc] initWithImage:Picture(@"shuffle-row")];
        row.accessoryView = icon;
    }
    return row;
}

TATrackRow *TADequeueTrackRow(UITableView *table) {
    return [table dequeueReusableCellWithIdentifier:@"t"]
               ?: [[TATrackRow alloc] initWithStyle:UITableViewCellStyleDefault
                                    reuseIdentifier:@"t"];
}

TARow *TACoverRow(UITableView *table) {
    TARow *row = [table dequeueReusableCellWithIdentifier:@"a"];
    if (!row) {
        row = [[TARow alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"a"];
        TACoverView *cover = [[TACoverView alloc] initWithFrame:CGRectMake(0, 0, 50, 49)];
        cover.tag = TARowCoverTag;
        [row.contentView addSubview:cover];
        // An indentation of 50 points moves the text to the right of the cover.
        row.indentationWidth = 1;
        row.indentationLevel = 50;
    }
    return row;
}

TARow *TATapeRow(UITableView *table, TAPlaylist *playlist) {
    TARow *row = [table dequeueReusableCellWithIdentifier:@"tape"];
    if (!row) {
        row = [[TARow alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"tape"];
        UIImageView *tape = [[UIImageView alloc] initWithFrame:CGRectMake(9, 9, 65, 41.5)];
        tape.tag = TARowCoverTag;
        [row.contentView addSubview:tape];
        row.indentationWidth = 1;
        row.indentationLevel = 72;
        row.accessoryView = [[UIImageView alloc] initWithImage:Picture(@"chevron")
                                              highlightedImage:Picture(@"chevron-w")];
    }
    [(UIImageView *)[row viewWithTag:TARowCoverTag]
        setImage:Picture(([NSString stringWithFormat:@"tape%d-s", playlist.color]))];
    row.textLabel.text = playlist.name;
    row.detailTextLabel.text = TASummary([[TALibrary shared] tracksIn:playlist]);
    return row;
}

TARow *TANewMixtapeRow(UITableView *table) {
    TARow *row = [table dequeueReusableCellWithIdentifier:@"n"]
                     ?: [[TARow alloc] initWithStyle:UITableViewCellStyleDefault
                                     reuseIdentifier:@"n"];
    row.textLabel.text = Tr(@"New Mixtape…");
    return row;
}

void TAAskForNewMixtape(void (^done)(TAPlaylist *)) {
    AskForText(Tr(@"New Mixtape"), Tr(@"What do you want to write on the label?"), nil, Tr(@"Name"),
               Tr(@"Save"), ^(NSString *name) {
                   TAPlaylist *playlist = [[TALibrary shared] newPlaylist:name];
                   if (done) done(playlist);
               });
}
