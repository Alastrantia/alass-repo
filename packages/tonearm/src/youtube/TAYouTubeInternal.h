// What the TAYouTube files share. Other files do not import this header.
#import "TACore.h"
#import "TAJSON.h"

@interface TAYouTube (Request)
// One request to YouTube Music, for example path "search" or "browse". Returns the JSON or nil.
+ (id)music:(NSString *)path body:(NSDictionary *)body error:(NSError **)error;
@end

@interface TAYouTube (Parsing)
+ (TATrack *)trackFromListItem:(NSDictionary *)item; // a row of a list
+ (TATrack *)trackFromPanel:(NSDictionary *)item;    // a row of the "up next" panel
+ (TAAlbum *)albumFromListItem:(NSDictionary *)item;
@end
