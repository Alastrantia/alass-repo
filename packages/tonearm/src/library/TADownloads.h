// The download queue: saves songs for offline use, one at a time.
#import <Foundation/Foundation.h>
#import "TACore.h"

// Use it on the main thread only.
@interface TADownloads : NSObject
+ (TADownloads *)shared;
- (void)download:(NSArray *)tracks;
- (void)cancel:(TATrack *)track;
- (void)deleteFile:(TATrack *)track;
- (void)resumePending;
- (float)progress:(TATrack *)track; // -1 not in the queue, 0…1 otherwise
@property (nonatomic, readonly) int pending;
+ (unsigned long long)bytesUsed;
+ (unsigned long long)cacheBytes;
+ (void)clearCache;
@end
