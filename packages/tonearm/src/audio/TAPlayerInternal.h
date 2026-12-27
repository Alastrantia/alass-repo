// The state of TAPlayer, shared by the TAPlayer*.m files.
#import "TAPlayer.h"

@interface TAPlayer () {
    TAEngine *_engine;
    NSMutableArray *_queue;
    NSMutableArray *_unshuffled; // the queue before shuffle
    NSInteger _index;
    NSString *_source;
    BOOL _shuffle;
    TARepeat _repeat;
    TAStream *_preload; // the next song, loaded in advance
    NSTimer *_sleepTimer;
    NSDate *_sleepAt;
    BOOL _sleepAfterSong;
    int _failuresInRow;
    double _resumeAt; // the position to start at, while nothing is loaded in the engine
    BOOL _loadedOnce; // the engine has a song of this queue
    BOOL _playCounted;
    BOOL _resumeAfterInterruption;
    BOOL _radioBusy;
    NSString *_radioSeed; // the video id of the last radio request
}
- (void)postChange;
- (void)loadIndex:(NSInteger)i at:(double)time;
- (NSInteger)followingIndex; // -1 = nothing is left
- (void)dropPreload;
- (void)preloadNext;
@end

@interface TAPlayer (QueueInternal)
- (void)queueChanged;
- (void)shuffleAroundCurrent:(TATrack *)track;
- (void)restoreOrderAroundCurrent:(TATrack *)track;
- (void)continueWithRadio; // the queue ends soon: continue with similar songs
@end

@interface TAPlayer (SystemInternal)
- (void)updateNowPlaying; // the lock screen and the music controls
- (void)observeAudioSession;
@end
