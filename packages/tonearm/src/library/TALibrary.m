// The music library: one pool of tracks, the mixtapes, the sorted lists and the save to disk.
#import "TALibrary.h"

// The smart mixtapes hold this many tracks at most.
static const NSUInteger kMostRecentlyAdded = 100;
static const NSUInteger kMostPlayed = 25;

// Changes are collected for this long before the app writes the file.
static const NSTimeInterval kSaveDelay = 2;

@implementation TAPlaylist
@end

@implementation TALibrary {
    NSMutableDictionary *_pool; // vid -> TATrack: each track that the app knows
    NSMutableArray *_playlists;
    BOOL _dirty;                          // there are changes that are not on disk yet
    NSArray *_songs, *_albums, *_artists; // sorted lists, nil after a change
}

+ (TALibrary *)shared {
    static TALibrary *library;
    if (!library) library = [TALibrary new];
    return library;
}

- (instancetype)init {
    if ((self = [super init])) {
        _pool = [NSMutableDictionary dictionary];
        _playlists = [NSMutableArray array];
        NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:TADocs(@"Library.plist")];
        for (NSDictionary *entry in saved[@"tracks"]) {
            TATrack *track = [TATrack fromDict:entry];
            if (track.vid && track.title) _pool[track.vid] = track;
        }
        for (NSDictionary *entry in saved[@"playlists"]) {
            TAPlaylist *playlist = [TAPlaylist new];
            playlist.pid = entry[@"id"];
            playlist.name = entry[@"name"];
            playlist.color = [entry[@"color"] intValue];
            playlist.vids = [entry[@"tracks"] mutableCopy] ?: [NSMutableArray array];
            if (playlist.name) [_playlists addObject:playlist];
        }
        _recentSearches = saved[@"searches"] ?: @[];
        _session = saved[@"session"];
    }
    return self;
}

- (NSArray *)playlists {
    return _playlists;
}

- (TATrack *)track:(NSString *)vid {
    return _pool[vid];
}

- (TATrack *)intern:(TATrack *)track {
    TATrack *stored = _pool[track.vid];
    if (stored) { // search knows more than an old entry (or the other way round)
        if (!stored.album && track.album) {
            stored.album = track.album;
            stored.albumId = track.albumId;
            stored.cover = track.cover ?: stored.cover;
        }
        if (!stored.number) stored.number = track.number;
        if (!stored.duration) stored.duration = track.duration;
        return stored;
    }
    _pool[track.vid] = track;
    return track;
}

#pragma mark views

// Sort without case, accents and a leading article (English and German).
static NSString *SortKey(NSString *name) {
    NSString *folded =
        [name stringByFoldingWithOptions:NSDiacriticInsensitiveSearch | NSCaseInsensitiveSearch
                                  locale:nil]
            ?: @"";
    for (NSString *article in @[ @"the ", @"der ", @"die ", @"das " ])
        if ([folded hasPrefix:article] && folded.length > article.length)
            return [folded substringFromIndex:article.length];
    return folded;
}

- (NSArray *)songs {
    if (_songs) return _songs;
    // Compute each sort key one time only: the comparator runs many times.
    NSMutableArray *keyed = [NSMutableArray array];
    for (TATrack *track in _pool.allValues)
        if (track.inLibrary) [keyed addObject:@[ SortKey(track.title), track ]];
    [keyed sortUsingComparator:^NSComparisonResult(id first, id second) {
        return [first[0] localizedStandardCompare:second[0]];
    }];
    NSMutableArray *sorted = [NSMutableArray arrayWithCapacity:keyed.count];
    for (NSArray *pair in keyed)
        [sorted addObject:pair[1]];
    return _songs = sorted;
}

- (NSArray *)albums {
    if (_albums) return _albums;
    NSMutableDictionary *byKey = [NSMutableDictionary dictionary];
    for (TATrack *track in self.songs) { // a song without an album stands on the shelf as a single
        NSString *key = track.albumId ?: (track.album ?: track.vid);
        TAAlbum *album = byKey[key];
        if (!album) {
            album = byKey[key] = [TAAlbum new];
            album.browseId = track.albumId;
            album.title = track.album ?: track.title;
            album.artist = track.artist;
            album.cover = track.cover;
            album.tracks = [NSMutableArray array];
        }
        [(NSMutableArray *)album.tracks addObject:track];
    }
    for (TAAlbum *album in byKey.allValues) // by position on the album, then by title
        [(NSMutableArray *)album.tracks
            sortUsingComparator:^NSComparisonResult(TATrack *first, TATrack *second) {
                return first.number == second.number  ? [first.title compare:second.title]
                       : first.number < second.number ? -1
                                                      : 1;
            }];
    return _albums = [byKey.allValues sortedArrayUsingComparator:^NSComparisonResult(
                                          TAAlbum *first, TAAlbum *second) {
               NSComparisonResult byArtist = [SortKey(first.artist) compare:SortKey(second.artist)];
               return byArtist ? byArtist : [SortKey(first.title) compare:SortKey(second.title)];
           }];
}

// The artist under which a song by "A, B & C" is listed: "A", but only if there is also a song by
// "A" alone. Thus "Simon & Garfunkel" and "Tyler, The Creator" stay complete.
static NSString *LeadArtist(NSString *name, NSSet *allNames) {
    NSString *lead = name;
    for (NSString *separator in @[ @", ", @" & ", @" und " ]) {
        NSUInteger end = [name rangeOfString:separator].location;
        if (end == NSNotFound || end >= lead.length) continue;
        NSString *start = [name substringToIndex:end];
        if ([allNames containsObject:start]) lead = start;
    }
    return lead;
}

- (NSArray *)artists {
    if (_artists) return _artists;
    NSSet *allNames = [NSSet setWithArray:[self.songs valueForKey:@"artist"]];
    NSMutableDictionary *byName = [NSMutableDictionary dictionary];
    for (TATrack *track in self.songs) {
        NSString *name = track.artist ? LeadArtist(track.artist, allNames) : Tr(@"Unknown Artist");
        if (!byName[name]) byName[name] = [NSMutableArray array];
        [byName[name] addObject:track];
    }
    NSArray *names =
        [byName.allKeys sortedArrayUsingComparator:^NSComparisonResult(id first, id second) {
            return [SortKey(first) compare:SortKey(second)];
        }];
    NSMutableArray *artists = [NSMutableArray array];
    for (NSString *name in names)
        [artists addObject:@[ name, byName[name] ]];
    return _artists = artists;
}

// A mixtape of the tracks with the highest value of one TATrack property (date or play count).
// "Recently Added" shows library songs only. The other two also show songs that are not saved.
- (TAPlaylist *)smartPlaylist:(NSString *)name sortedBy:(NSString *)property {
    TAPlaylist *playlist = [TAPlaylist new];
    playlist.pid = property;
    playlist.name = name;
    playlist.smart = YES;
    playlist.color = 5;
    playlist.vids = [NSMutableArray array];
    BOOL libraryOnly = [property isEqualToString:@"added"];
    NSMutableArray *candidates = [NSMutableArray array];
    for (TATrack *track in _pool.allValues)
        if ([[track valueForKey:property] doubleValue] > 0 && (track.inLibrary || !libraryOnly))
            [candidates addObject:track];
    [candidates sortUsingComparator:^NSComparisonResult(id first, id second) {
        return [[second valueForKey:property] compare:[first valueForKey:property]];
    }];
    for (TATrack *track in candidates) {
        [playlist.vids addObject:track.vid];
        if (playlist.vids.count == (libraryOnly ? kMostRecentlyAdded : kMostPlayed)) break;
    }
    return playlist;
}

- (NSArray *)smartPlaylists {
    return @[
        [self smartPlaylist:Tr(@"Recently Added") sortedBy:@"added"],
        [self smartPlaylist:Tr(@"Recently Played") sortedBy:@"lastPlayed"],
        [self smartPlaylist:Tr(@"Top 25 Most Played") sortedBy:@"plays"]
    ];
}

- (NSArray *)tracksIn:(TAPlaylist *)playlist {
    NSMutableArray *tracks = [NSMutableArray array];
    for (NSString *vid in playlist.vids)
        if (_pool[vid]) [tracks addObject:_pool[vid]];
    return tracks;
}

#pragma mark edits

- (void)add:(NSArray *)tracks {
    double now = [NSDate timeIntervalSinceReferenceDate];
    int newCount = 0;
    NSMutableArray *toDownload = [NSMutableArray array];
    for (TATrack *candidate in tracks) {
        TATrack *track = [self intern:candidate];
        if (!track.inLibrary) {
            track.inLibrary = YES;
            // 1 ms apart, so that "Recently Added" keeps the order of one batch.
            track.added = now - 0.001 * newCount++;
        }
        if (!track.downloaded) [toDownload addObject:track];
    }
    [self changed];
    if (TAPref(@"autoDownload")) [[TADownloads shared] download:toDownload];
}

- (void)remove:(TATrack *)candidate {
    TATrack *track = _pool[candidate.vid];
    if (!track) return;
    [[TADownloads shared] cancel:track];
    [[TADownloads shared] deleteFile:track];
    track.inLibrary = NO;
    track.added = 0;
    for (TAPlaylist *playlist in _playlists)
        [playlist.vids removeObject:track.vid];
    [self changed];
}

- (TAPlaylist *)newPlaylist:(NSString *)name {
    TAPlaylist *playlist = [TAPlaylist new];
    playlist.pid =
        [NSString stringWithFormat:@"%08x%04x", (unsigned)[[NSDate date] timeIntervalSince1970],
                                   arc4random() & 0xffff];
    playlist.name = name;
    playlist.color = (int)_playlists.count % 5; // the five cassette colours take turns
    playlist.vids = [NSMutableArray array];
    [_playlists addObject:playlist];
    [self changed];
    return playlist;
}

- (void)removePlaylist:(TAPlaylist *)playlist {
    [_playlists removeObject:playlist];
    [self changed];
}

- (void)movePlaylist:(NSUInteger)from to:(NSUInteger)to {
    id playlist = _playlists[from];
    [_playlists removeObjectAtIndex:from];
    [_playlists insertObject:playlist atIndex:to];
    [self changed];
}

- (void)add:(NSArray *)tracks to:(TAPlaylist *)playlist {
    [self add:tracks];
    for (TATrack *track in tracks)
        if (![playlist.vids containsObject:track.vid]) [playlist.vids addObject:track.vid];
    [self changed];
}

- (void)played:(TATrack *)candidate {
    TATrack *track = [self intern:candidate];
    track.plays++;
    track.lastPlayed = [NSDate timeIntervalSinceReferenceDate];
    [self saveSoon];
}

- (void)setRecentSearches:(NSArray *)searches {
    _recentSearches = searches;
    [self saveSoon];
}

- (void)setSession:(NSDictionary *)session {
    _session = session;
    [self saveSoon];
}

#pragma mark saving

- (void)changed {
    _songs = _albums = _artists = nil;
    [self saveSoon];
    [[NSNotificationCenter defaultCenter] postNotificationName:TALibraryChanged object:nil];
}

- (void)saveSoon {
    if (_dirty) return;
    _dirty = YES;
    [self performSelector:@selector(saveLater) withObject:nil afterDelay:kSaveDelay];
}

- (void)saveLater {
    if (_dirty) [self write:NO];
}

- (void)saveNow {
    [self write:YES];
}

// A copy of everything that goes into Library.plist. The save thread can use it safely.
- (NSDictionary *)propertyList {
    NSMutableSet *used = [NSMutableSet set];
    for (TAPlaylist *playlist in _playlists)
        [used addObjectsFromArray:playlist.vids];
    for (NSDictionary *item in _session[@"queue"])
        if (item[@"vid"]) [used addObject:item[@"vid"]];
    NSMutableArray *tracks = [NSMutableArray array];
    for (TATrack *track in _pool.allValues)
        if (track.inLibrary || track.downloaded || track.plays || [used containsObject:track.vid])
            [tracks addObject:track.dict]; // passing search hits are forgotten
    NSMutableArray *playlists = [NSMutableArray array];
    for (TAPlaylist *playlist in _playlists)
        [playlists addObject:@{
            @"id" : playlist.pid,
            @"name" : playlist.name,
            @"color" : @(playlist.color),
            @"tracks" : [playlist.vids copy]
        }];
    NSMutableDictionary *plist =
        [@{@"tracks" : tracks, @"playlists" : playlists, @"searches" : _recentSearches}
            mutableCopy];
    if (_session) plist[@"session"] = _session;
    return plist;
}

// The file is written on a serial queue. With wait, the call returns after the file is on disk.
- (void)write:(BOOL)wait {
    _dirty = NO;
    NSDictionary *plist = [self propertyList];
    static dispatch_queue_t queue;
    if (!queue) queue = dispatch_queue_create("tonearm.save", NULL);
    dispatch_block_t writeFile = ^{
        NSData *data =
            [NSPropertyListSerialization dataWithPropertyList:plist
                                                       format:NSPropertyListBinaryFormat_v1_0
                                                      options:0
                                                        error:NULL];
        if (![data writeToFile:TADocs(@"Library.plist") atomically:YES])
            TALog(@"could not save the library");
    };
    if (wait)
        dispatch_sync(queue, writeFile);
    else
        dispatch_async(queue, writeFile);
}
@end
