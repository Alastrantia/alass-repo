// The model of the music library: the tracks and the mixtapes, saved in Documents/Library.plist.
// It also imports the download queue and the cover pictures, so one import gives all three.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "TACore.h"

// A mixtape of the user, or a smart mixtape that the library computes.
@interface TAPlaylist : NSObject
@property (nonatomic, copy) NSString *pid, *name;
@property (nonatomic) int color; // cassette colour, 0…4. Smart mixtapes use 5.
@property (nonatomic, strong) NSMutableArray *vids;
@property (nonatomic) BOOL smart; // computed, read-only
@end

// All tracks that the app knows, and the user mixtapes. Use it on the main thread only.
@interface TALibrary : NSObject
+ (TALibrary *)shared;
@property (nonatomic, readonly) NSArray *playlists; // user mixtapes
- (NSArray *)smartPlaylists;
- (TATrack *)track:(NSString *)vid;   // the stored object, or nil
- (TATrack *)intern:(TATrack *)track; // stored twin of a search result (added to the pool if new)
- (NSArray *)songs;                   // library songs, A–Z
- (NSArray *)albums;                  // TAAlbum with tracks, sorted by artist
- (NSArray *)artists;                 // @[name, tracks]
- (NSArray *)tracksIn:(TAPlaylist *)playlist;
- (void)add:(NSArray *)tracks;   // to the library; downloads if the user wants that
- (void)remove:(TATrack *)track; // from library, mixtapes and disk
- (TAPlaylist *)newPlaylist:(NSString *)name;
- (void)removePlaylist:(TAPlaylist *)playlist;
- (void)movePlaylist:(NSUInteger)from to:(NSUInteger)to;
- (void)add:(NSArray *)tracks to:(TAPlaylist *)playlist;
- (void)changed; // save soon + notify
- (void)played:(TATrack *)track;
- (void)saveNow;
@property (nonatomic, strong) NSArray *recentSearches;
@property (nonatomic, strong) NSDictionary *session; // queue of the last launch
@end

#import "TADownloads.h"
#import "TACovers.h"
