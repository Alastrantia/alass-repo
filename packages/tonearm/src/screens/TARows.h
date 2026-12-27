// The table rows that more than one screen uses.
#import "TAScreens.h"

extern const NSInteger TARowCoverTag; // the tag of the cover view in a row from TACoverRow

TARow *TAShuffleRow(UITableView *table);
TATrackRow *TADequeueTrackRow(UITableView *table);
TARow *TACoverRow(UITableView *table); // cover, title and second line: for an album or an artist
TARow *TATapeRow(UITableView *table, TAPlaylist *playlist); // a small cassette with its name
TARow *TANewMixtapeRow(UITableView *table);
// Ask for a name, then make the mixtape. done can be nil.
void TAAskForNewMixtape(void (^done)(TAPlaylist *playlist));
