// TAPlayer: setup, play and pause, the engine events, the next song in advance and the sleep timer.
// The queue is in TAPlayerQueue.m, the system controls are in TAPlayerSystem.m.
#import "TAPlayerInternal.h"

#define CACHE_LIMIT (150 << 20) // bytes of songs that the cache keeps

@interface TAPlayer () <TAEngineDelegate>
@end
@implementation TAPlayer
+ (TAPlayer *)shared {
    static TAPlayer *player;
    if (!player) player = [TAPlayer new];
    return player;
}
- (instancetype)init {
    if ((self = [super init])) {
        _engine = [TAEngine new];
        _engine.delegate = self;
        _queue = [NSMutableArray array];
        _index = -1;
        _engine.normalize = TAPref(@"soundCheck");
        _engine.eqPreset = (int)[[NSUserDefaults standardUserDefaults] integerForKey:@"eq"];
        _shuffle = TAPref(@"shuffle");
        _repeat = (TARepeat)[[NSUserDefaults standardUserDefaults] integerForKey:@"repeat"];
#ifdef LINEN_DEV
        if (getenv("LINEN_SILENT")) {
            _engine.offline = YES;
            [NSThread detachNewThreadSelector:@selector(fakeOutput) toTarget:self withObject:nil];
        }
#endif
        [self observeAudioSession];
        [NSTimer scheduledTimerWithTimeInterval:1
                                         target:self
                                       selector:@selector(tick)
                                       userInfo:nil
                                        repeats:YES];
    }
    return self;
}
#ifdef LINEN_DEV
// Takes audio from the engine at real speed and drops it: no sound.
- (void)fakeOutput {
    enum { FramesPerSecond = 44100, Frames = FramesPerSecond / 10, BytesPerFrame = 4 };
    SInt16 *buffer = malloc(Frames * BytesPerFrame);
    for (;;) {
        [_engine render:buffer frames:Frames];
        usleep(100000);
    }
}
#endif

#pragma mark state

- (TATrack *)track {
    return _index >= 0 && _index < (NSInteger)_queue.count ? _queue[_index] : nil;
}
- (NSArray *)queue {
    return _queue;
}
- (BOOL)playing {
    return _engine.playing;
}
- (BOOL)waiting {
    return _engine.buffering;
}
- (double)position {
    return _loadedOnce ? _engine.position : _resumeAt;
}
- (double)duration {
    double duration =
        _loadedOnce && [_engine.current.track isEqual:self.track] ? _engine.current.duration : 0;
    return duration ? duration : self.track.duration;
}
- (float)loaded {
    return _loadedOnce && [_engine.current.track isEqual:self.track] ? _engine.current.loaded
           : _loadedOnce                                             ? 1
                                                                     : 0;
}
- (void)postChange {
    [[NSNotificationCenter defaultCenter] postNotificationName:TAPlayerChanged object:nil];
}

#pragma mark settings

- (void)setShuffle:(BOOL)shuffle {
    _shuffle = shuffle;
    TASetPref(@"shuffle", shuffle);
    TATrack *track = self.track;
    if (!track) {
        [self postChange];
        return;
    }
    if (shuffle)
        [self shuffleAroundCurrent:track];
    else if (_unshuffled)
        [self restoreOrderAroundCurrent:track];
    [self queueChanged];
}
- (void)setRepeat:(TARepeat)repeat {
    _repeat = repeat;
    [[NSUserDefaults standardUserDefaults] setInteger:repeat forKey:@"repeat"];
    [self queueChanged];
}

#pragma mark transport

// The one place that starts a song of the queue.
- (void)loadIndex:(NSInteger)i at:(double)time {
    TAStream *previous = _engine.current;
    TAStream *ready = _preload && [_preload.track isEqual:_queue[i]] ? _preload : nil;
    if (ready) {
        _engine.next = nil;
        _preload = nil;
    } else
        [self dropPreload];
    _index = i;
    _loadedOnce = YES;
    _resumeAt = 0;
    _playCounted = NO;
    TAStream *stream = ready ?: [[TAStream alloc] initWithTrack:_queue[i]];
    [_engine play:stream at:time];
    // Stop the download of the song that the user left.
    if (previous && previous != stream && previous.state == TAStreamLoading) [previous cancel];
    [self postChange];
    [self updateNowPlaying];
}
- (void)toggle {
    if (self.playing)
        [self pause];
    else
        [self resume];
}
- (void)pause {
    [_engine pause];
    [self postChange];
    [self updateNowPlaying];
    [self saveSession];
}
- (void)resume {
    if (!self.track) return;
    if (!_loadedOnce || _engine.current.state == TAStreamFailed) {
        [self loadIndex:_index at:self.position];
        return;
    }
    [_engine resume];
    [self postChange];
    [self updateNowPlaying];
}
- (void)forward {
    NSInteger next =
        _index + 1 < (NSInteger)_queue.count ? _index + 1 : (_repeat == TARepeatAll ? 0 : -1);
    if (next >= 0) {
        _failuresInRow = 0;
        [self loadIndex:next at:0];
    } else
        [self continueWithRadio];
}
- (void)back {
    if (self.position > 3 || _index <= 0)
        [self seek:0];
    else
        [self loadIndex:_index - 1 at:0];
}
- (void)jump:(NSInteger)i {
    if (i >= 0 && i < (NSInteger)_queue.count) {
        _failuresInRow = 0;
        [self loadIndex:i at:0];
    }
}
- (void)seek:(double)time {
    if (!self.track) return;
    if (_loadedOnce)
        [_engine seek:time];
    else
        _resumeAt = time;
    [self updateNowPlaying];
}

#pragma mark next song

- (NSInteger)followingIndex {
    if (_repeat == TARepeatOne) return _index;
    if (_index + 1 < (NSInteger)_queue.count) return _index + 1;
    return _repeat == TARepeatAll && _queue.count ? 0 : -1;
}
- (void)dropPreload {
    _engine.next = nil;
    if (_preload && _preload != _engine.current) [_preload cancel];
    _preload = nil;
}
// When the current song is complete on the phone, load the next one. This gives a gapless change,
// and the music continues in a tunnel.
- (void)preloadNext {
    if (_preload || !_loadedOnce || _sleepAfterSong) return;
    TAStream *current = _engine.current;
    if (!current || current.state != TAStreamDone || ![current.track isEqual:self.track]) return;
    NSInteger next = [self followingIndex];
    if (next < 0) {
        [self continueWithRadio];
        return;
    }
    _preload = [[TAStream alloc] initWithTrack:_queue[next]];
    [_preload start];
    _engine.next = _preload;
}

#pragma mark engine events

- (void)engine:(TAEngine *)engine didStart:(TAStream *)stream {
    _failuresInRow = 0;
    // True if the engine went to the next song by itself.
    if (stream == _preload || ![stream.track isEqual:self.track]) {
        _preload = nil;
        _playCounted = NO;
        NSInteger i = [self followingIndex];
        // The user can edit the queue in the last seconds of a song.
        if (i < 0 || ![_queue[i] isEqual:stream.track]) i = [_queue indexOfObject:stream.track];
        if (i != NSNotFound && i >= 0) _index = i;
    }
    if (stream.duration && !stream.track.duration)
        stream.track.duration = (int)(stream.duration + 0.5);
    [self postChange];
    [self updateNowPlaying];
    NSString *current = stream.track.vid;
    TABackground(^{ [TAStream trimCache:CACHE_LIMIT keep:current]; });
}
// Nothing plays now. The next resume loads the song again.
- (void)rest {
    _loadedOnce = NO;
    _resumeAt = 0;
    [self postChange];
    [self updateNowPlaying];
}
- (void)engine:(TAEngine *)engine didFinish:(TAStream *)stream {
    if (_sleepAfterSong) {
        [self sleepIn:0 afterSong:NO];
        [_engine pause];
        NSInteger next = [self followingIndex];
        if (next >= 0) _index = next;
        [self rest];
        return;
    }
    NSInteger next = [self followingIndex];
    if (next >= 0) {
        [self loadIndex:next at:0];
        return;
    }
    if (_radioBusy) return; // the radio continues when it has songs
    [_engine pause];
    _index = 0;
    [self rest];
}
- (void)engine:(TAEngine *)engine didFail:(TAStream *)stream {
    NSString *message = stream.error.localizedDescription ?: Tr(@"The song could not be played.");
    if (stream == _preload) _preload = nil;
    BOOL offline = [stream.error.domain isEqualToString:NSURLErrorDomain];
    [[NSNotificationCenter defaultCenter]
        postNotificationName:@"TAProblem"
                      object:nil
                    userInfo:@{@"title" : stream.track.title ?: @"", @"text" : message}];
    NSInteger next = [self followingIndex];
    // Skip the song, but stop after 4 failures or if the network is the cause.
    if (!offline && _repeat != TARepeatOne && next > _index && ++_failuresInRow < 4)
        [self loadIndex:next at:0];
    else {
        [_engine pause];
        [self postChange];
        [self updateNowPlaying];
    }
}
- (void)engineBufferingChanged:(TAEngine *)engine {
    [self postChange];
}

#pragma mark clock and sleep timer

- (void)tick {
    if (!self.playing) return;
    [self preloadNext];
    // A play counts after half of the song, or after 30 s.
    if (!_playCounted && self.position > MIN(30, self.duration / 2) && self.duration > 0) {
        _playCounted = YES;
        [[TALibrary shared] played:self.track];
    }
}
- (void)sleepIn:(NSTimeInterval)seconds afterSong:(BOOL)afterSong {
    [_sleepTimer invalidate];
    _sleepTimer = nil;
    _sleepAt = nil;
    _sleepAfterSong = afterSong;
    _engine.fade = 1;
    if (afterSong) [self dropPreload];
    if (seconds > 0) {
        _sleepAt = [NSDate dateWithTimeIntervalSinceNow:seconds];
        _sleepTimer = [NSTimer scheduledTimerWithTimeInterval:0.5
                                                       target:self
                                                     selector:@selector(sleepTick)
                                                     userInfo:nil
                                                      repeats:YES];
    }
    [self postChange];
}
// The sound fades out in the last 10 s.
- (void)sleepTick {
    double left = _sleepAt.timeIntervalSinceNow;
    if (left < 10) _engine.fade = MAX(0, left / 10);
    if (left <= 0) {
        [self pause];
        // Reset the fade after the pause is complete.
        [self performSelector:@selector(endSleep) withObject:nil afterDelay:1];
        [_sleepTimer invalidate];
        _sleepTimer = nil;
    }
}
- (void)endSleep {
    [self sleepIn:0 afterSong:NO];
}
@end
