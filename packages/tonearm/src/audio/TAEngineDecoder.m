// The decoder thread: it takes AAC packets from the stream, converts them to 16-bit stereo and
// writes them into the ring buffer. It also reports to the delegate what the listener hears.
#import "TAEngineInternal.h"
#import "TACore.h"
#include <sys/time.h>

#define IDLE_WAIT_NANOSECONDS 60000000LL     // 60 ms
#define PAUSED_WAIT_NANOSECONDS 2000000000LL // 2 s
#define PREROLL_SECONDS 0.35                 // audio in the ring before the first sound
#define REBUFFER_SECONDS 0.8                 // audio in the ring before the sound comes back

// The data of the thread between two turns of the loop.
typedef struct {
    SInt16 *pcm;   // one decoded chunk
    int skip;      // frames to drop after a seek
    double openAt; // where to start in the new stream
    BOOL needOpen; // the stream is not open yet
} DecodeState;

// The input callback of the AudioConverter. Gives one AAC packet.
static OSStatus FeedPacket(AudioConverterRef converter, UInt32 *ioPackets, AudioBufferList *buffers,
                           AudioStreamPacketDescription **description, void *context) {
    TAEngine *engine = (__bridge TAEngine *)context;
    if (engine->_segment && engine->_packet >= engine->_segment.count) {
        engine->_segment = nil;
        engine->_segmentIndex++;
        engine->_packet = 0;
    }
    if (!engine->_segment) {
        if (engine->_segmentIndex >= engine->_decodeStream.segmentCount) {
            engine->_sourceEnded = YES;
            *ioPackets = 0;
            return noErr;
        }
        // Never block here: a seek must get through.
        if (![engine->_decodeStream hasSegment:engine->_segmentIndex]) {
            *ioPackets = 0;
            return 'wait';
        }
        engine->_segment = [engine->_decodeStream segment:engine->_segmentIndex];
        if (!engine->_segment) {
            engine->_sourceFailed = YES;
            *ioPackets = 0;
            return 'fail';
        }
        if (engine->_packet >= engine->_segment.count) engine->_packet = engine->_segment.count - 1;
        [engine->_decodeStream prefer:engine->_segmentIndex];
    }
    uint32_t offset = engine->_segment.offsets[engine->_packet];
    uint32_t size = engine->_segment.sizes[engine->_packet];
    buffers->mBuffers[0].mData = (uint8_t *)engine->_segment.data.bytes + offset;
    buffers->mBuffers[0].mDataByteSize = size;
    buffers->mBuffers[0].mNumberChannels = (UInt32)engine->_decodeStream.format.mChannelsPerFrame;
    engine->_packetDescription.mStartOffset = 0;
    engine->_packetDescription.mVariableFramesInPacket = 0;
    engine->_packetDescription.mDataByteSize = size;
    if (description) *description = &engine->_packetDescription;
    engine->_packet++;
    *ioPackets = 1;
    return noErr;
}

@implementation TAEngine (Decoder)

- (BOOL)openConverter:(TAStream *)stream {
    if (_converter) {
        AudioConverterDispose(_converter);
        _converter = NULL;
    }
    AudioStreamBasicDescription input = stream.format, output = {0};
    _outputChannels = input.mChannelsPerFrame == 1 ? 1 : 2;
    output.mFormatID = kAudioFormatLinearPCM;
    output.mSampleRate = OUTPUT_RATE;
    output.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked;
    output.mChannelsPerFrame = _outputChannels;
    output.mBitsPerChannel = 16;
    output.mFramesPerPacket = 1;
    output.mBytesPerFrame = output.mBytesPerPacket = 2 * _outputChannels;
    OSStatus status = -1;
#if TARGET_OS_IPHONE && !TARGET_OS_MACCATALYST
    // The software decoder continues to work in the background, through interruptions and next to
    // other apps. The hardware decoder does not.
    AudioClassDescription software = {kAudioDecoderComponentType, input.mFormatID,
                                      kAppleSoftwareAudioCodecManufacturer};
    status = AudioConverterNewSpecific(&input, &output, 1, &software, &_converter);
#endif
    if (status != noErr) status = AudioConverterNew(&input, &output, &_converter);
    if (status != noErr) {
        TALog(@"AudioConverterNew: %d", (int)status);
        return NO;
    }
    NSData *cookie = stream.cookie;
    if (cookie.length)
        AudioConverterSetProperty(_converter, kAudioConverterDecompressionMagicCookie,
                                  (UInt32)cookie.length, cookie.bytes);
    return YES;
}
// Marks that the audio from here on comes from `stream`. Call it with the lock.
- (void)addMark:(double)time stream:(TAStream *)stream {
    if (_markCount == MARK_COUNT) { // drop the oldest
        memmove(_marks, _marks + 1, (MARK_COUNT - 1) * sizeof(TAMark));
        _markCount--;
    }
    _lastToken++;
    _streamsByToken[@(_lastToken)] = stream;
    _marks[_markCount++] = (TAMark){_written, time, _lastToken};
}

#pragma mark reports

// Finds what the delegate must hear about: a stream that became audible, ended or failed.
- (void)findEventsLocked:(TAStream *__strong *)started
                finished:(TAStream *__strong *)finished
                  failed:(TAStream *__strong *)failed {
    TAStream *heard = [self heardLocked];
    int heardToken = -1;
    for (int i = 0; i < _markCount; i++)
        if (_marks[i].frame <= _read && _read < _written) heardToken = _marks[i].token;
    if (heardToken >= 0 && heardToken != _reportedToken && !_prerolling) {
        _reportedToken = heardToken;
        *started = heard;
    }
    if (_ended && _read == _written && heard) {
        *finished = heard;
        _ended = NO;
        _markCount = 0;
        _startTime = heard.duration;
    }
    if (_failed && _read == _written) {
        *failed = _decodeStream;
        _failed = NO;
    }
}
// Waits until a command or the audio thread wakes us, or for a short time. A paused player needs
// the thread only for commands, so it sleeps longer. This saves battery.
- (void)waitLocked {
    BOOL paused = !_playing && !_stopWhenQuiet;
    struct timeval now;
    gettimeofday(&now, NULL);
    long long nanoseconds =
        now.tv_usec * 1000LL + (paused ? PAUSED_WAIT_NANOSECONDS : IDLE_WAIT_NANOSECONDS);
    struct timespec until = {now.tv_sec + (long)(nanoseconds / 1000000000),
                             (long)(nanoseconds % 1000000000)};
    pthread_cond_timedwait(&_wake, &_lock, &until);
}

#pragma mark open

// Waits for the header of the new stream, then goes to the start time and opens the converter.
- (void)openSource:(DecodeState *)state {
    if (!_decodeStream.headerReady) {
        TAStreamState streamState = _decodeStream.state;
        if (streamState == TAStreamFailed || streamState == TAStreamCancelled) {
            state->needOpen = NO;
            pthread_mutex_lock(&_lock);
            if (!_hasCommand) {
                _decoding = NO;
                _failed = YES;
            }
            pthread_mutex_unlock(&_lock);
        } else
            usleep(20000);
        return;
    }
    state->needOpen = NO;
    double duration = _decodeStream.duration;
    // Do not start in the last 0.3 s.
    double time = state->openAt < duration - 0.3 ? state->openAt : MAX(0, duration - 0.3);
    double segmentStart;
    _segmentIndex = [_decodeStream segmentAt:time start:&segmentStart];
    double secondsPerPacket =
        _decodeStream.format.mFramesPerPacket / _decodeStream.format.mSampleRate;
    int packet = (int)((time - segmentStart) / secondsPerPacket);
    int lead = MIN(packet, 2); // the decoder needs one or two packets before its output is correct
    _packet = packet - lead;
    state->skip = (int)((time - segmentStart - _packet * secondsPerPacket) * OUTPUT_RATE);
    if (state->skip < 0) state->skip = 0;
    _segment = nil;
    _sourceEnded = _sourceFailed = NO;
    [_decodeStream prefer:_segmentIndex];
    BOOL open = [self openConverter:_decodeStream];
    pthread_mutex_lock(&_lock);
    if (!_hasCommand) {
        if (open)
            [self addMark:time stream:_decodeStream];
        else {
            _decoding = NO;
            _failed = YES;
        }
    }
    pthread_mutex_unlock(&_lock);
}

#pragma mark decode

// Makes stereo, drops the frames before the seek target, sets the level and copies into the ring.
- (void)writeFrames:(UInt32)frameCount state:(DecodeState *)state {
    SInt16 *pcm = state->pcm;
    if (_outputChannels == 1) // mono to stereo, from the end so that it works in place
        for (int i = (int)frameCount - 1; i >= 0; i--)
            pcm[2 * i] = pcm[2 * i + 1] = pcm[i];
    int dropped = MIN(state->skip, (int)frameCount);
    state->skip -= dropped;
    UInt32 length = frameCount - dropped;
    SInt16 *source = pcm + 2 * dropped;
    double gain = _normalize ? _decodeStream.gain : 1;
    if (gain < 0.999) TAScaleSamples(source, 2 * length, (int)(gain * 32768));
    pthread_mutex_lock(&_lock);
    if (!_hasCommand) {
        for (UInt32 i = 0; i < length;) { // two parts if it passes the end of the ring
            UInt32 at = (UInt32)((_written + i) & RING_MASK), k = MIN(length - i, RING_FRAMES - at);
            memcpy(_ring + 2 * at, source + 2 * i, k * 4);
            i += k;
        }
        _written += length;
        if (_prerolling && _written - _read > OUTPUT_RATE * PREROLL_SECONDS) _prerolling = NO;
        if (_starved && _written - _read > OUTPUT_RATE * REBUFFER_SECONDS) _starved = NO;
    }
    pthread_mutex_unlock(&_lock);
}
// The stream has no more packets: continue with the next one without a gap, or end.
- (void)advanceToNext:(DecodeState *)state {
    pthread_mutex_lock(&_lock);
    if (!_hasCommand) {
        _prerolling = _starved = NO;
        if (_next) {
            _source = _decodeStream = _next;
            _next = nil;
            state->openAt = 0;
            state->needOpen = YES;
            [_decodeStream start];
        } else {
            _decoding = NO;
            _ended = YES;
        }
    }
    pthread_mutex_unlock(&_lock);
}
- (void)decodeChunk:(DecodeState *)state {
    AudioBufferList buffers;
    buffers.mNumberBuffers = 1;
    buffers.mBuffers[0].mNumberChannels = _outputChannels;
    buffers.mBuffers[0].mData = state->pcm;
    buffers.mBuffers[0].mDataByteSize = CHUNK_FRAMES * 2 * _outputChannels;
    UInt32 frameCount = CHUNK_FRAMES;
    OSStatus status = AudioConverterFillComplexBuffer(_converter, FeedPacket, (__bridge void *)self,
                                                      &frameCount, &buffers, NULL);
    if (status != noErr && status != 'wait' && status != 'fail') {
        TALog(@"decode: %d", (int)status);
        if (!frameCount) _sourceFailed = YES;
    }
    if (frameCount)
        [self writeFrames:frameCount state:state];
    else if (_sourceEnded)
        [self advanceToNext:state];
    else if (_sourceFailed || _decodeStream.state == TAStreamFailed ||
             _decodeStream.state == TAStreamCancelled) {
        // A failed stream can still play the segments that it has.
        if (!_sourceFailed && [_decodeStream hasSegment:_segmentIndex]) return;
        pthread_mutex_lock(&_lock);
        if (!_hasCommand) {
            _prerolling = _starved = NO;
            _decoding = NO;
            _failed = YES;
        }
        pthread_mutex_unlock(&_lock);
    } else { // wait for the network
        [_decodeStream prefer:_segmentIndex];
        usleep(30000);
    }
}

#pragma mark loop

- (void)decodeLoop {
    @autoreleasepool {
        [[NSThread currentThread] setName:@"tonearm.decode"];
        [NSThread setThreadPriority:0.8];
    }
    DecodeState state = {malloc(CHUNK_FRAMES * 4), 0, 0, NO};
    for (;;)
        @autoreleasepool {
            pthread_mutex_lock(&_lock);
            if (_hasCommand) {
                _hasCommand = NO;
                _decodeStream = _source;
                state.openAt = _startTime;
                state.needOpen = _decodeStream != nil;
                _decoding = _decodeStream != nil;
                _segment = nil;
            }
            TAStream *started = nil, *finished = nil, *failed = nil;
            [self findEventsLocked:&started finished:&finished failed:&failed];
            BOOL buffering = _playing && _decodeStream && (_prerolling || _starved) &&
                             (_decoding || state.needOpen);
            BOOL bufferingChanged = buffering != _buffering;
            _buffering = buffering;
            BOOL quiet = _stopWhenQuiet && _rate <= 0;
            if (quiet) _stopWhenQuiet = NO;
            uint64_t room = RING_FRAMES - (_written - _read);
            BOOL work = state.needOpen || (_decoding && room >= CHUNK_FRAMES);
            if (!work && !started && !finished && !failed && !bufferingChanged && !quiet)
                [self waitLocked];
            pthread_mutex_unlock(&_lock);

            if (started) TAMain(^{ [_delegate engine:self didStart:started]; });
            if (finished) TAMain(^{ [_delegate engine:self didFinish:finished]; });
            if (failed) TAMain(^{ [_delegate engine:self didFail:failed]; });
            if (bufferingChanged) TAMain(^{ [_delegate engineBufferingChanged:self]; });
            if (quiet)
                TAMain(^{
                    if (!_playing) [self stopOutput];
                });
            if (!work) continue;

            if (state.needOpen)
                [self openSource:&state];
            else
                [self decodeChunk:&state];
        }
}
@end
