// The player of the app: the queue, play and pause, radio, sleep timer and the system controls.
#import "TALibrary.h"
#import "TAEngine.h"

typedef enum { TARepeatOff, TARepeatAll, TARepeatOne } TARepeat;

@interface TAPlayer : NSObject // main thread only
+ (TAPlayer *)shared;
@property (nonatomic, readonly) TAEngine *engine;
@property (nonatomic, readonly) NSArray *queue; // in the order of play
@property (nonatomic, readonly) NSInteger index;
@property (nonatomic, readonly) TATrack *track; // nil = nothing loaded
@property (nonatomic, readonly) BOOL playing, waiting;
@property (nonatomic) BOOL shuffle;
@property (nonatomic) TARepeat repeat;
@property (nonatomic, readonly) double position, duration;
@property (nonatomic, readonly) float loaded;
@property (nonatomic, readonly) NSDate *sleepAt; // nil = no timer
@property (nonatomic, readonly) BOOL sleepAfterSong;
// What plays now: "mix:<id>", "album:<id>", … Lists use it to mark themselves.
@property (nonatomic, copy) NSString *source;
- (void)toggle;
- (void)pause;
- (void)resume;
- (void)forward;
- (void)back; // goes to the start of the song after 3 s, as the iPod does
- (void)jump:(NSInteger)i;
- (void)seek:(double)time;
- (void)sleepIn:(NSTimeInterval)seconds afterSong:(BOOL)afterSong; // 0 and NO cancel it
@end

@interface TAPlayer (Queue)
- (void)play:(NSArray *)tracks from:(NSInteger)i source:(NSString *)source;
- (void)playShuffled:(NSArray *)tracks source:(NSString *)source;
- (void)playNext:(NSArray *)tracks;
- (void)enqueue:(NSArray *)tracks;
- (void)removeAt:(NSInteger)i;
- (void)moveFrom:(NSInteger)from to:(NSInteger)to;
- (void)clearUpcoming;
- (void)startRadio:(TATrack *)track;
- (void)radioFromHere; // the song plays on, and similar songs replace the rest of the queue
- (void)saveSession;
- (void)restoreSession;
@end

@interface TAPlayer (System)
- (void)remote:(UIEvent *)event; // the headset and lock screen controls
@end
