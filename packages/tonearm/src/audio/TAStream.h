// One song as a source of AAC segments: from a file on the phone, or from YouTube while it plays.
#import "TACore.h"
#import "TAMP4.h"

typedef enum {
    TAStreamIdle,
    TAStreamLoading,
    TAStreamDone,
    TAStreamFailed,
    TAStreamCancelled
} TAStreamState;

// Plays from disk if the file is complete. Otherwise it loads the file from YouTube, segment by
// segment, into a sparse file. It always continues from the position of the listener.
@interface TAStream : NSObject
@property (nonatomic, strong, readonly) TATrack *track;
@property (readonly) TAStreamState state;
@property (strong, readonly) NSError *error;
@property (readonly) double duration; // 0 until the header is there
@property (readonly) float loaded;    // 0…1
@property (readonly) BOOL headerReady;
@property (readonly) double gain; // loudness normalisation factor
@property (readonly) AudioStreamBasicDescription format;
@property (readonly) NSData *cookie;
@property (readonly) int segmentCount;
@property (readonly) NSString *path;     // where the bytes are now
+ (NSString *)songPath:(NSString *)vid;  // permanent
+ (NSString *)cachePath:(NSString *)vid; // complete, but iOS or the app can delete it
+ (void)trimCache:(unsigned long long)maxBytes keep:(NSString *)vid;
- (instancetype)initWithTrack:(TATrack *)track;
- (void)start;
- (void)cancel;
- (BOOL)keep;                  // move the finished file to its permanent place
- (BOOL)waitHeader;            // blocks; NO on failure
- (TASegment *)segment:(int)i; // blocks until loaded; nil on failure or cancel
- (BOOL)hasSegment:(int)i;
- (int)segmentAt:(double)time start:(double *)start;
- (void)prefer:(int)segment; // load from here on
@end
