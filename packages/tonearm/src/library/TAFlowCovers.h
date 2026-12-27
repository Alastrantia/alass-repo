// The pictures of Cover Flow: a cover and its reflection, in the exact size for the screen. As on
// the iPod, they are files without compression. So the phone can show them immediately.
#import "TALibrary.h"

extern const CGFloat TAFlowSide, TAFlowReflection; // the height of the two parts in points
extern NSString *const TAFlowCoverReady;           // a notification: there is a new file

@interface TAFlowCovers : NSObject
// Makes the missing files in the background, in this order, and removes the files of other albums.
// Always give it all albums of the library.
+ (void)prepare:(NSArray *)albums;
+ (id)pictureOf:(TAAlbum *)album; // a CGImage, or nil if there is no file yet
+ (id)emptySleeve;                // a CGImage
@end
