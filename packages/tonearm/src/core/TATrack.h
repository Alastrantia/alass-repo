// The model: one song (TATrack), and one album or playlist (TAAlbum).
#import <Foundation/Foundation.h>

@interface TATrack : NSObject <NSCopying>
@property (nonatomic, copy) NSString *vid, *title, *artist, *album, *albumId, *cover;
@property (nonatomic) int duration;    // seconds, 0 = unknown
@property (nonatomic) int number;      // position on the album, 0 = unknown
@property (nonatomic) double loudness; // dB above the reference level of YouTube
@property (nonatomic) BOOL inLibrary, downloaded;
@property (nonatomic) double added, lastPlayed;
@property (nonatomic) int plays;
+ (TATrack *)fromDict:(NSDictionary *)dictionary;
- (NSDictionary *)dict;
@end

@interface TAAlbum : NSObject // an album or a playlist: a search result or a page
@property (nonatomic, copy) NSString *browseId, *title, *artist, *year, *cover;
@property (nonatomic, strong) NSArray *tracks;
- (NSString *)firstVid;   // the ID of the first song, or nil
- (NSString *)sourceName; // the name of this list for the player
@end
