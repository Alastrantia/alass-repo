// YouTube without an API key: search, album pages, lyrics and the address of the audio.
#import "TATrack.h"

typedef enum { TASearchSongs, TASearchAlbums, TASearchVideos } TASearchKind;

// Where the audio of one song is.
@interface TAStreamInfo : NSObject
@property (nonatomic, copy) NSString *url, *userAgent, *client;
@property (nonatomic) long long length; // bytes
@property (nonatomic) double loudness;  // dB above the reference level of YouTube
@end

// The code of the error if YouTube takes the app for a bot. A new try can succeed: it uses a new
// connection and a new visitor id.
enum { TAYouTubeSaysBot = 2 };

// All calls block. Run them through TABackground.
@interface TAYouTube : NSObject
+ (TAStreamInfo *)resolve:(NSString *)vid attempt:(int)attempt error:(NSError **)error;
// nil if the text is not a YouTube link with a video id.
+ (NSString *)videoIdFromText:(NSString *)text;
+ (NSString *)playlistIdFromText:(NSString *)text;
@end

@interface TAYouTube (Browse)
// `*more`: give the token to continue (or nil). The call puts the next token there.
+ (NSArray *)search:(NSString *)query
               kind:(TASearchKind)kind
               more:(NSString **)more
              error:(NSError **)error;
+ (NSArray *)suggest:(NSString *)prefix;
// An album (id starts with MPRE) or a playlist (id starts with VL).
+ (TAAlbum *)page:(NSString *)browseId error:(NSError **)error;
+ (NSArray *)radioFor:(NSString *)vid error:(NSError **)error;
+ (NSString *)lyricsFor:(NSString *)vid;
+ (TAAlbum *)chart; // the list of popular songs in this country
+ (TATrack *)trackInfo:(NSString *)vid;
@end
