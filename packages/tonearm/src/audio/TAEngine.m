// The control of TAEngine, for the main thread. The audio goes this way: decoder thread
// (TAEngineDecoder.m), ring buffer, render callback (TAEngineRender.m), audio graph
// (TAEngineOutput.m).
#import "TAEngineInternal.h"

@implementation TAEngine

- (instancetype)init {
    if ((self = [super init])) {
        _ring = calloc(RING_FRAMES * 2, sizeof(SInt16));
        pthread_mutex_init(&_lock, NULL);
        pthread_cond_init(&_wake, NULL);
        _outputQueue = dispatch_queue_create("engine.output", DISPATCH_QUEUE_SERIAL);
        _streamsByToken = [NSMutableDictionary dictionary];
        _speed = 1;
        _fade = 1;
        _normalize = YES;
        _rampSeconds = 1;
        _reportedToken = -1;
        [NSThread detachNewThreadSelector:@selector(decodeLoop) toTarget:self withObject:nil];
    }
    return self;
}

- (TAStream *)current {
    pthread_mutex_lock(&_lock);
    TAStream *stream = _source;
    pthread_mutex_unlock(&_lock);
    return stream;
}
- (TAStream *)next {
    pthread_mutex_lock(&_lock);
    TAStream *stream = _next;
    pthread_mutex_unlock(&_lock);
    return stream;
}
- (void)setNext:(TAStream *)next {
    pthread_mutex_lock(&_lock);
    _next = next;
    pthread_mutex_unlock(&_lock);
}
- (BOOL)playing {
    return _playing;
}
- (BOOL)buffering {
    return _buffering;
}
- (void)levels:(float *)left right:(float *)right {
    *left = _playing ? _levelLeft : 0;
    *right = _playing ? _levelRight : 0;
}

#pragma mark position

// The last mark that the audio thread passed tells which stream is audible.
- (TAStream *)heardLocked {
    int token = -1;
    for (int i = 0; i < _markCount; i++)
        if (_marks[i].frame <= _read) token = _marks[i].token;
    return token < 0 ? nil : _streamsByToken[@(token)];
}
- (double)position {
    pthread_mutex_lock(&_lock);
    double position = _startTime;
    for (int i = 0; i < _markCount; i++)
        if (_marks[i].frame <= _read)
            position = _marks[i].time + (_read - _marks[i].frame) / OUTPUT_RATE;
    pthread_mutex_unlock(&_lock);
    return position;
}

#pragma mark commands

// Drops all audio in the ring. Call it with the lock.
- (void)flushLocked {
    _read = _written;
    _phase = 0;
    _markCount = 0;
    _ended = _starved = _failed = NO;
    _prerolling = YES;
    _reportedToken = -1;
}
- (void)play:(TAStream *)stream at:(double)time {
    [stream start];
    pthread_mutex_lock(&_lock);
    _source = stream;
    _next = nil;
    _startTime = time;
    _hasCommand = YES;
    [self flushLocked];
    [_streamsByToken removeAllObjects];
    pthread_cond_broadcast(&_wake);
    pthread_mutex_unlock(&_lock);
    [self resume];
}
- (void)seek:(double)time {
    pthread_mutex_lock(&_lock);
    // The decoder can be in the next song while the listener still hears the one before it. Seek in
    // the song that is audible.
    TAStream *stream = [self heardLocked] ?: _source;
    if (stream) {
        if (stream != _source) {
            _next = _source;
            _source = stream;
        }
        _startTime = MAX(0, time);
        _hasCommand = YES;
        [self flushLocked];
        [_streamsByToken removeAllObjects];
    }
    pthread_cond_broadcast(&_wake);
    pthread_mutex_unlock(&_lock);
}
- (void)resume {
    pthread_mutex_lock(&_lock);
    _playing = YES;
    _stopWhenQuiet = NO;
    _targetRate = _speed;
    if (!_vinyl) _rate = _speed;
    _rampSeconds = 0.45;
    pthread_cond_broadcast(&_wake);
    pthread_mutex_unlock(&_lock);
    [self startOutput];
}
- (void)pause {
    pthread_mutex_lock(&_lock);
    _playing = NO;
    _targetRate = 0;
    _rampSeconds = _vinyl ? 0.75 : 0.02; // a turntable stops slowly, else only a short fade
    _stopWhenQuiet = YES;
    if (_starved || _prerolling) _rate = 0;
    pthread_mutex_unlock(&_lock);
    if (_buffering) {
        _buffering = NO;
        [_delegate engineBufferingChanged:self];
    }
}
- (void)stop {
    [self pause];
    pthread_mutex_lock(&_lock);
    _source = _next = nil;
    _hasCommand = YES;
    [self flushLocked];
    pthread_cond_broadcast(&_wake);
    pthread_mutex_unlock(&_lock);
}

#pragma mark settings

- (void)setSpeed:(float)speed {
    pthread_mutex_lock(&_lock);
    _speed = speed;
    if (_playing) {
        _targetRate = speed;
        _rampSeconds = 0.3;
    }
    pthread_mutex_unlock(&_lock);
}
- (void)setEqPreset:(int)preset {
    if (preset == _eqPreset) return;
    // If the graph already has the equalizer, only change its preset. Else build a new graph.
    BOOL sameGraph = _eqPreset && preset;
    _eqPreset = preset;
    if (sameGraph)
        [self applyPreset];
    else
        [self restartOutput];
}
@end
