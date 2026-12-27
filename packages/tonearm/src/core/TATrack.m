// The model. A TATrack converts to and from a dictionary, which is its format on disk.
// Two tracks are equal if they have the same YouTube video id.
#import "TATrack.h"

@implementation TATrack
+ (TATrack *)fromDict:(NSDictionary *)dictionary {
    TATrack *track = [TATrack new];
    track.vid = dictionary[@"vid"];
    track.title = dictionary[@"title"];
    track.artist = dictionary[@"artist"];
    track.album = dictionary[@"album"];
    track.albumId = dictionary[@"albumId"];
    track.cover = dictionary[@"cover"];
    track.duration = [dictionary[@"duration"] intValue];
    track.number = [dictionary[@"number"] intValue];
    track.loudness = [dictionary[@"loudness"] doubleValue];
    track.inLibrary = [dictionary[@"lib"] boolValue];
    track.downloaded = [dictionary[@"dl"] boolValue];
    track.added = [dictionary[@"added"] doubleValue];
    track.lastPlayed = [dictionary[@"last"] doubleValue];
    track.plays = [dictionary[@"plays"] intValue];
    return track;
}
- (NSDictionary *)dict {
    NSMutableDictionary *dictionary = [NSMutableDictionary dictionary];
    if (_vid) dictionary[@"vid"] = _vid;
    if (_title) dictionary[@"title"] = _title;
    if (_artist) dictionary[@"artist"] = _artist;
    if (_album) dictionary[@"album"] = _album;
    if (_albumId) dictionary[@"albumId"] = _albumId;
    if (_cover) dictionary[@"cover"] = _cover;
    dictionary[@"duration"] = @(_duration);
    dictionary[@"number"] = @(_number);
    dictionary[@"loudness"] = @(_loudness);
    dictionary[@"lib"] = @(_inLibrary);
    dictionary[@"dl"] = @(_downloaded);
    dictionary[@"added"] = @(_added);
    dictionary[@"last"] = @(_lastPlayed);
    dictionary[@"plays"] = @(_plays);
    return dictionary;
}
- (id)copyWithZone:(NSZone *)zone {
    return [TATrack fromDict:[self dict]];
}
- (BOOL)isEqual:(id)other {
    return [other isKindOfClass:[TATrack class]] && [((TATrack *)other).vid isEqualToString:_vid];
}
- (NSUInteger)hash {
    return _vid.hash;
}
@end

@implementation TAAlbum

- (NSString *)firstVid {
    return self.tracks.count ? [self.tracks[0] vid] : nil;
}

- (NSString *)sourceName {
    return [@"album:" stringByAppendingString:self.browseId ?: self.firstVid ?: @""];
}

@end
