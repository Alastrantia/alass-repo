// The screens of the app, and the few functions that screens share.
#import "TASkin.h"

@interface TASearchVC : TAVC
- (void)searchFor:(NSString *)q; // also accepts a YouTube link
@end
@interface TASongsVC : TAVC // all songs, or all artists
@end
@interface TATrackListVC : TAVC // the songs of one artist
// The block gets the tracks again after each change of the library.
- (instancetype)initWithTitle:(NSString *)t
                       tracks:(NSArray * (^)(void))tracks
                       source:(NSString *)src;
@end
@interface TAShelfVC : TAVC // the albums, on a record shelf
@end
@interface TAAlbumVC : TAVC // an album or a playlist
// local: the album comes from the library, not from YouTube.
- (instancetype)initWithAlbum:(TAAlbum *)a local:(BOOL)local;
@end
@interface TAMixtapesVC : TAVC
@end
@interface TAMixtapeVC : TAVC // one mixtape with its cassette
- (instancetype)initWithPlaylist:(TAPlaylist *)p;
@end
@interface TASettingsVC : TAVC
@end
@interface TANowVC : UIViewController // the player
+ (instancetype)shared;               // the only one
- (void)showPage:(int)p;              // 0 = cover, 1 = turntable, 2 = meters
- (void)showQueue:(BOOL)on;
- (void)showLyrics:(BOOL)on;
@end
@interface TACoverFlowVC : UIViewController // landscape
@end
@interface TATabs : UIViewController // the four tabs of the library
- (void)select:(NSInteger)i;
@property (nonatomic, readonly) NSArray *navs; // one navigation controller for each tab
@end
NSString *TASummary(NSArray *tracks); // "12 songs, 47 minutes"
