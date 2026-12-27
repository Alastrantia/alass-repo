// Makes TATrack and TAAlbum objects from the list rows that YouTube Music sends.
#import "TAYouTubeInternal.h"

@implementation TAYouTube (Parsing)

static BOOL IsArtistSeparator(NSString *text) {
    return [@[ @", ", @" & ", @" x ", @" und " ] containsObject:text];
}

// Reads a line such as "Daft Punk, Pharrell Williams • Random Access Memories • 6:10" into artist,
// album and duration. The runs carry browse ids, which tell an artist (UC…) from an album (MPRE…).
// Runs with plain text are separators, counts or lengths.
+ (void)fill:(TATrack *)track fromRuns:(NSArray *)runs {
    NSMutableString *artist = [NSMutableString string];
    int part = 0; // the parts are divided by " • "
    BOOL sawArtist = NO;
    NSMutableString *plain = [NSMutableString string];
    for (id run in runs) {
        NSString *text = TAJSONString(run, @"text");
        NSString *browseId = TAJSONString(run, @"navigationEndpoint.browseEndpoint.browseId");
        if (!text) continue;
        if ([text isEqualToString:@" • "]) {
            part++;
            continue;
        }
        if ([browseId hasPrefix:@"MPRE"]) {
            track.album = text;
            track.albumId = browseId;
            continue;
        }
        int seconds = TASecondsFromClock(text);
        if (seconds) {
            track.duration = seconds;
            continue;
        }
        if ([browseId hasPrefix:@"UC"]) {
            // The first linked artist removes earlier text that is not in part 0.
            if (!sawArtist) [artist setString:part == 0 ? artist : @""];
            sawArtist = YES;
            [artist appendString:text];
            continue;
        }
        if (part == 0 || (sawArtist && !browseId && artist.length && IsArtistSeparator(text)))
            [artist appendString:text];
        else if (!plain.length)
            [plain appendString:text];
    }
    // Remove a separator at the end.
    while ([artist hasSuffix:@", "] || [artist hasSuffix:@" & "]) {
        NSUInteger separatorLength = [artist hasSuffix:@", "] ? 2 : 3;
        [artist
            deleteCharactersInRange:NSMakeRange(artist.length - separatorLength, separatorLength)];
    }
    if (artist.length && !track.artist) track.artist = artist;
}
// Column 0 is the title. The other columns have the artist and the album.
+ (TATrack *)trackFromListItem:(NSDictionary *)item {
    NSArray *columns = TAJSONList(item, @"flexColumns");
    id titleText = TAJSONValue(columns, @"0.musicResponsiveListItemFlexColumnRenderer.text");
    NSString *vid =
        TAJSONString(item, @"playlistItemData.videoId")
            ?: TAJSONString(titleText, @"runs.0.navigationEndpoint.watchEndpoint.videoId");
    if (!vid || !TAJSONText(titleText)) return nil;
    TATrack *track = [TATrack new];
    track.vid = vid;
    track.title = TAJSONText(titleText);
    track.cover = TAJSONThumbnail(TAJSONValue(item, @"thumbnail"));
    for (NSUInteger k = 1; k < columns.count; k++) {
        NSArray *runs =
            TAJSONList(columns[k], @"musicResponsiveListItemFlexColumnRenderer.text.runs");
        BOOL linked = NO;
        for (id run in runs)
            if (TAJSONValue(run, @"navigationEndpoint.browseEndpoint.browseId")) linked = YES;
        if (k == 1 || linked) [self fill:track fromRuns:runs];
    }
    NSString *length = TAJSONText(
        TAJSONValue(item, @"fixedColumns.0.musicResponsiveListItemFixedColumnRenderer.text"));
    if (length && !track.duration) track.duration = TASecondsFromClock(length);
    track.number = TAJSONText(TAJSONValue(item, @"index")).intValue;
    return track;
}
+ (TAAlbum *)albumFromListItem:(NSDictionary *)item {
    NSString *browseId = TAJSONString(item, @"navigationEndpoint.browseEndpoint.browseId");
    if (!browseId) return nil;
    TAAlbum *album = [TAAlbum new];
    album.browseId = browseId;
    album.cover = TAJSONThumbnail(TAJSONValue(item, @"thumbnail"));
    album.title = TAJSONText(
        TAJSONValue(item, @"flexColumns.0.musicResponsiveListItemFlexColumnRenderer.text"));
    NSMutableArray *artists = [NSMutableArray array];
    for (id run in TAJSONList(
             item, @"flexColumns.1.musicResponsiveListItemFlexColumnRenderer.text.runs")) {
        NSString *text = TAJSONString(run, @"text");
        if (!text) continue;
        if ([TAJSONString(run, @"navigationEndpoint.browseEndpoint.browseId") hasPrefix:@"UC"])
            [artists addObject:text];
        else if (text.length == 4 && text.intValue > 1900) // a year
            album.year = text;
    }
    album.artist = [artists componentsJoinedByString:@", "];
    return album.title ? album : nil;
}
+ (TATrack *)trackFromPanel:(NSDictionary *)item {
    TATrack *track = [TATrack new];
    track.vid = TAJSONString(item, @"videoId");
    track.title = TAJSONText(TAJSONValue(item, @"title"));
    track.cover = TAJSONThumbnail(TAJSONValue(item, @"thumbnail"));
    [self fill:track fromRuns:TAJSONList(item, @"longBylineText.runs")];
    int length = TASecondsFromClock(TAJSONText(TAJSONValue(item, @"lengthText")));
    if (length) track.duration = length;
    return track.vid && track.title ? track : nil;
}
@end
