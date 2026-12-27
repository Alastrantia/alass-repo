// The calls that find music: search, suggestions, album and playlist pages, radio, lyrics and the
// chart. All of them use the YouTube Music endpoints, which give square album covers.
#import "TAYouTubeInternal.h"

@implementation TAYouTube (Browse)

+ (NSArray *)search:(NSString *)query
               kind:(TASearchKind)kind
               more:(NSString **)more
              error:(NSError **)error {
    // The filter of each TASearchKind, as YouTube Music encodes it.
    static NSString *const filters[] = {
        @"EgWKAQIIAWoKEAkQBRAKEAMQBA==", @"EgWKAQIYAWoKEAkQBRAKEAMQBA==",
        @"EgWKAQIQAWoKEAkQBRAKEAMQBA=="};
    NSString *token = more ? *more : nil;
    NSDictionary *body =
        token ? @{@"continuation" : token} : @{@"query" : query, @"params" : filters[kind]};
    id json = [self music:@"search" body:body error:error];
    if (!json) return nil;
    NSMutableArray *results = [NSMutableArray array];
    for (NSDictionary *item in TAJSONFindAll(json, @"musicResponsiveListItemRenderer")) {
        id result =
            kind == TASearchAlbums ? [self albumFromListItem:item] : [self trackFromListItem:item];
        if (result) [results addObject:result];
    }
    if (more) {
        id continuation = TAJSONFindFirst(json, @"nextContinuationData");
        *more = TAJSONString(continuation, @"continuation");
    }
    return results;
}
+ (NSArray *)suggest:(NSString *)prefix {
    id json = [self music:@"music/get_search_suggestions" body:@{@"input" : prefix} error:NULL];
    NSMutableArray *suggestions = [NSMutableArray array];
    for (id renderer in TAJSONFindAll(json, @"searchSuggestionRenderer")) {
        NSString *text = TAJSONText(TAJSONValue(renderer, @"suggestion"));
        if (text) [suggestions addObject:text];
    }
    return suggestions;
}

#pragma mark pages

// Puts the title, artist, cover and year of the page header into the album.
static void ReadPageHeader(TAAlbum *album, id json) {
    id header = TAJSONFindFirst(json, @"musicResponsiveHeaderRenderer");
    album.title = TAJSONText(TAJSONValue(header, @"title"));
    album.artist = TAJSONText(TAJSONValue(header, @"straplineTextOne"));
    album.cover = TAJSONThumbnail(TAJSONValue(header, @"thumbnail"));
    for (id run in TAJSONList(header, @"subtitle.runs")) {
        NSString *text = TAJSONString(run, @"text");
        if (text.length == 4 && text.intValue > 1900) album.year = text;
    }
}
// The songs of a page. A long playlist comes in parts, and each part has a token for the next one.
+ (NSMutableArray *)tracksOfPage:(id)json album:(TAAlbum *)album isAlbum:(BOOL)isAlbum {
    NSString *browseId = album.browseId;
    NSMutableArray *tracks = [NSMutableArray array];
    for (int pages = 0; pages < 30; pages++)
        @autoreleasepool { // a playlist can have hundreds of songs
            id shelf = pages ? json
                             : (TAJSONFindFirst(json, @"musicPlaylistShelfRenderer")
                                    ?: TAJSONFindFirst(json, @"musicShelfRenderer"));
            for (NSDictionary *item in TAJSONFindAll(shelf, @"musicResponsiveListItemRenderer")) {
                TATrack *track = [self trackFromListItem:item];
                if (!track) continue; // grey entries have no video
                if (isAlbum) {
                    track.album = album.title;
                    track.albumId = browseId;
                    track.cover = album.cover;
                    if (!track.artist) track.artist = album.artist;
                    if (!track.number) track.number = (int)tracks.count + 1;
                }
                [tracks addObject:track];
            }
            NSString *token =
                isAlbum ? nil
                        : TAJSONString(TAJSONFindFirst(shelf, @"continuationItemRenderer"),
                                       @"continuationEndpoint.continuationCommand.token");
            if (!token) break;
            json = [self music:@"browse" body:@{@"continuation" : token} error:NULL];
            if (!json) break;
        }
    return tracks;
}
+ (TAAlbum *)page:(NSString *)browseId error:(NSError **)error {
    id json = [self music:@"browse" body:@{@"browseId" : browseId} error:error];
    if (!json) return nil;
    TAAlbum *album = [TAAlbum new];
    album.browseId = browseId;
    ReadPageHeader(album, json);
    BOOL isAlbum = [browseId hasPrefix:@"MPRE"];
    NSMutableArray *tracks = [self tracksOfPage:json album:album isAlbum:isAlbum];
    if (!tracks.count) {
        if (error) *error = TAError(Tr(@"There are no playable songs in here."));
        return nil;
    }
    album.tracks = tracks;
    if (!album.cover) album.cover = [tracks[0] cover];
    return album;
}

#pragma mark songs

+ (NSArray *)radioFor:(NSString *)vid error:(NSError **)error {
    id json = [self music:@"next"
                     body:@{
                         @"videoId" : vid,
                         @"playlistId" : [@"RDAMVM" stringByAppendingString:vid],
                         @"isAudioOnly" : @YES
                     }
                    error:error];
    NSMutableArray *tracks = [NSMutableArray array];
    for (NSDictionary *item in TAJSONFindAll(json, @"playlistPanelVideoRenderer")) {
        TATrack *track = [self trackFromPanel:item];
        if (track && ![track.vid isEqualToString:vid]) [tracks addObject:track];
    }
    return tracks;
}
+ (TATrack *)trackInfo:(NSString *)vid {
    id json = [self music:@"next" body:@{@"videoId" : vid, @"isAudioOnly" : @YES} error:NULL];
    for (NSDictionary *item in TAJSONFindAll(json, @"playlistPanelVideoRenderer")) {
        TATrack *track = [self trackFromPanel:item];
        if ([track.vid isEqualToString:vid]) return track;
    }
    return nil;
}
// The lyrics are on a separate page. Its id starts with MPLY.
+ (NSString *)lyricsFor:(NSString *)vid {
    id json = [self music:@"next" body:@{@"videoId" : vid, @"isAudioOnly" : @YES} error:NULL];
    for (id tab in TAJSONFindAll(json, @"tabRenderer")) {
        NSString *browseId = TAJSONString(tab, @"endpoint.browseEndpoint.browseId");
        if (![browseId hasPrefix:@"MPLY"]) continue;
        id page = [self music:@"browse" body:@{@"browseId" : browseId} error:NULL];
        return TAJSONText(
            TAJSONValue(TAJSONFindFirst(page, @"musicDescriptionShelfRenderer"), @"description"));
    }
    return nil;
}
// The first playlist on the chart page that has songs.
+ (TAAlbum *)chart {
    id json = [self music:@"browse" body:@{@"browseId" : @"FEmusic_charts"} error:NULL];
    for (id item in TAJSONFindAll(json, @"musicTwoRowItemRenderer")) {
        NSString *browseId =
            TAJSONString(item, @"navigationEndpoint.browseEndpoint.browseId")
                ?: TAJSONString(item, @"title.runs.0.navigationEndpoint.browseEndpoint.browseId");
        if (![browseId hasPrefix:@"VL"]) continue;
        TAAlbum *album = [self page:browseId error:NULL];
        if (album.tracks.count) {
            album.title = TAJSONText(TAJSONValue(item, @"title")) ?: album.title;
            return album;
        }
    }
    return nil;
}
@end
