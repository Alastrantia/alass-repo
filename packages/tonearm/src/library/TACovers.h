// The loader of cover pictures, with its memory and disk caches.
#import <UIKit/UIKit.h>
#import "TACore.h"

typedef enum { TACoverSmall, TACoverShelf, TACoverLarge } TACoverSize; // 55, 90 and 320 pt squares

@interface TACovers : NSObject
+ (UIImage *)cached:(TATrack *)track size:(TACoverSize)size; // memory only
+ (void)load:(NSString *)url
         vid:(NSString *)vid
        size:(TACoverSize)size
        done:(void (^)(UIImage *img))done; // main thread; nil if there is none
+ (void)load:(TATrack *)track size:(TACoverSize)size done:(void (^)(UIImage *img))done;
+ (void)pin:(TATrack *)track; // keep offline
@end
