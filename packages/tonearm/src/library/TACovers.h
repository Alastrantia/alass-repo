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
// The same picture, but the method waits for it and does not keep it in memory. Not on the main
// thread.
+ (UIImage *)loadNow:(NSString *)url vid:(NSString *)vid size:(TACoverSize)size;
+ (NSString *)key:(NSString *)url
              vid:(NSString *)vid
             size:(TACoverSize)size; // the name of the file
+ (void)pin:(TATrack *)track;        // keep offline
@end
