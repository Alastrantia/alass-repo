// The state of TAEngine, shared by the TAEngine*.m files. Three threads use it:
// the main thread (control), the decoder thread (writes the ring) and the audio thread (reads the
// ring). `_lock` guards the shared fields.
#import "TAEngine.h"
#import <AudioUnit/AudioUnit.h>
#include <pthread.h>

#define OUTPUT_RATE 44100.0
#define RING_FRAMES (1u << 17) // ~3 s of stereo audio; a power of 2, so that RING_MASK works
#define RING_MASK (RING_FRAMES - 1)
#define CHUNK_FRAMES 2048 // the decoder makes this many frames at a time
#define MARK_COUNT 16

#if !TARGET_OS_IPHONE // the Mac test tool
#define kAudioUnitSubType_RemoteIO kAudioUnitSubType_DefaultOutput
#endif
#ifndef kAudioUnitSubType_AUiPodEQ
#define kAudioUnitSubType_AUiPodEQ 'ipeq'
#endif

// From ring frame `frame` on, the listener hears the stream `token` from the time `time`.
typedef struct {
    uint64_t frame;
    double time;
    int token;
} TAMark;

@interface TAEngine () {
  @package // the C callbacks in the other files read these fields
    __weak id<TAEngineDelegate> _delegate;
    BOOL _vinyl, _normalize, _offline;
    float _speed, _fade;
    int _eqPreset;

    // ---- the ring buffer (16-bit stereo) and the lock
    SInt16 *_ring;
    uint64_t _written, _read; // frame counters; they only go up
    pthread_mutex_t _lock;
    pthread_cond_t _wake; // wakes the decoder thread

    // ---- what the listener hears
    TAMark _marks[MARK_COUNT];
    int _markCount, _lastToken;
    int _reportedToken;                   // the last token that didStart reported
    NSMutableDictionary *_streamsByToken; // token to stream, guarded by _lock

    // ---- commands from the main thread to the decoder
    TAStream *_source, *_next;
    double _startTime; // where to start in _source
    BOOL _hasCommand;  // the decoder must take _source and _startTime

    // ---- state of playback
    BOOL _decoding, _ended, _starved, _failed, _playing, _buffering, _prerolling;
    BOOL _stopWhenQuiet;                    // stop the output when the record stands still
    float _rate, _targetRate, _rampSeconds; // the speed of the record, now and the goal
    double _phase;                          // position between two frames, guarded by _lock
    float _levelLeft, _levelRight;

    // ---- output. Only _outputQueue uses these: iOS can need 1 s to start the audio hardware.
    dispatch_queue_t _outputQueue;
    AUGraph _graph;
    BOOL _graphRunning, _startedBefore;
    AudioUnit _equalizer;

    // ---- only the decoder thread uses these
    AudioConverterRef _converter;
    TAStream *_decodeStream;
    TASegment *_segment;
    int _segmentIndex, _packet; // the next packet to decode
    AudioStreamPacketDescription _packetDescription;
    BOOL _sourceEnded, _sourceFailed;
    int _outputChannels;
}
- (TAStream *)heardLocked; // the stream that is audible; call it with the lock
@end

@interface TAEngine (Decoder)
- (void)decodeLoop; // the decoder thread
@end

@interface TAEngine (OutputControl)
- (void)startOutput;
- (void)stopOutput;
- (void)applyPreset;
@end

// The render callback of the audio graph.
OSStatus TAEngineRenderCallback(void *engine, AudioUnitRenderActionFlags *flags,
                                const AudioTimeStamp *time, UInt32 bus, UInt32 frameCount,
                                AudioBufferList *buffers);

// Multiplies 16-bit samples by gain / 32768. No memory and no locks: the audio thread uses it.
static inline void TAScaleSamples(SInt16 *samples, UInt32 count, int gain) {
    for (UInt32 i = 0; i < count; i++)
        samples[i] = (SInt16)((samples[i] * gain) >> 15);
}
