// The player of audio: it decodes a TAStream and plays it, with seek, gapless change, speed, fade
// and equalizer.
#import "TAStream.h"

@class TAEngine;
@protocol TAEngineDelegate <NSObject> // all calls come on the main thread
// The first sample of this stream is audible: after play:at:, after a seek, or after a gapless
// change.
- (void)engine:(TAEngine *)engine didStart:(TAStream *)stream;
- (void)engine:(TAEngine *)engine didFinish:(TAStream *)stream; // it ended and nothing is next
- (void)engine:(TAEngine *)engine didFail:(TAStream *)stream;
- (void)engineBufferingChanged:(TAEngine *)engine;
@end

@interface TAEngine : NSObject
@property (nonatomic, weak) id<TAEngineDelegate> delegate;
@property (readonly) TAStream *current;
@property (strong) TAStream *next; // starts without a gap when the current one ends
@property (readonly) double position;
@property (readonly) BOOL playing, buffering;
@property (nonatomic) BOOL vinyl; // pause slows the record down, it does not stop at once
@property (nonatomic) BOOL normalize;
@property (nonatomic) float speed;  // 1 = 33⅓; the pitch follows, as on a turntable
@property (nonatomic) float fade;   // 0…1 (sleep timer)
@property (nonatomic) int eqPreset; // index into eqNames, 0 = off
@property (nonatomic) BOOL offline; // no audio unit, the caller calls render: itself
- (void)play:(TAStream *)stream at:(double)time;
- (void)seek:(double)time;
- (void)pause;
- (void)resume;
- (void)stop;
- (void)levels:(float *)left right:(float *)right; // RMS 0…1 of the last moments
@end

@interface TAEngine (Output)
+ (NSArray *)eqNames;
- (void)prepareOutput; // optional: makes the first play faster
- (void)restartOutput; // after a reset of the media services, or after an interruption
@end

@interface TAEngine (Render)
// The audio unit calls this. Test tools call it directly.
- (void)render:(SInt16 *)output frames:(UInt32)frameCount;
@end
