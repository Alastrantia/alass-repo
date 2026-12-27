// The audio thread. It copies frames from the ring into the output, at the speed of the record.
// Rules for this file: no memory allocation, no Objective-C calls inside render, no lock that can
// block.
#import "TAEngineInternal.h"

// Normal speed: a plain copy, in two parts if it passes the end of the ring. Returns the number of
// frames.
static inline UInt32 CopyFrames(const SInt16 *ring, uint64_t read, uint64_t written, SInt16 *output,
                                UInt32 frameCount) {
    UInt32 available = (UInt32)MIN((uint64_t)frameCount, written - read);
    for (UInt32 i = 0; i < available;) {
        UInt32 at = (UInt32)((read + i) & RING_MASK), k = MIN(available - i, RING_FRAMES - at);
        memcpy(output + 2 * i, ring + 2 * at, k * 4);
        i += k;
    }
    return available;
}
// The RMS level of each channel. It reads each fourth frame only, to save time.
static inline void MeasureLevels(const SInt16 *output, UInt32 frameCount, float *left,
                                 float *right) {
    int64_t sumLeft = 0, sumRight = 0;
    for (UInt32 k = 0; k < frameCount; k += 4) {
        int l = output[2 * k], r = output[2 * k + 1];
        sumLeft += l * l;
        sumRight += r * r;
    }
    float scale = frameCount ? 4.f / frameCount : 0;
    *left = sqrtf(sumLeft * scale) / 32768;
    *right = sqrtf(sumRight * scale) / 32768;
}

@implementation TAEngine (Render)

// A different speed (33⅓/45, or the record that starts or stops): linear interpolation between two
// frames, and the rate moves to its goal. Call it with the lock. Returns the number of frames.
static inline UInt32 RenderAtRate(__unsafe_unretained TAEngine *engine, SInt16 *output,
                                  UInt32 frameCount) {
    UInt32 i = 0;
    float step = (engine->_targetRate > engine->_rate ? engine->_speed : -engine->_speed) /
                 (engine->_rampSeconds * OUTPUT_RATE);
    for (; i < frameCount; i++) {
        if (engine->_written - engine->_read < 2) {
            if (engine->_ended || !engine->_decoding) engine->_read = engine->_written;
            break;
        }
        const SInt16 *a = engine->_ring + 2 * (engine->_read & RING_MASK),
                     *b = engine->_ring + 2 * ((engine->_read + 1) & RING_MASK);
        float fraction = (float)engine->_phase;
        // The last part of a record that stops also becomes quiet.
        float volume =
            engine->_rate < 0.25f * engine->_speed ? engine->_rate / (0.25f * engine->_speed) : 1;
        output[2 * i] = (SInt16)((a[0] + (b[0] - a[0]) * fraction) * volume);
        output[2 * i + 1] = (SInt16)((a[1] + (b[1] - a[1]) * fraction) * volume);
        engine->_phase += engine->_rate;
        while (engine->_phase >= 1) {
            engine->_phase -= 1;
            engine->_read++;
        }
        if (engine->_rate != engine->_targetRate) {
            engine->_rate += step;
            if ((step > 0 && engine->_rate >= engine->_targetRate) ||
                (step < 0 && engine->_rate <= engine->_targetRate)) {
                engine->_rate = engine->_targetRate;
                if (engine->_rate == 1) engine->_phase = 0;
                if (engine->_rate <= 0) {
                    i++;
                    break;
                }
            }
        }
    }
    return i;
}

- (void)render:(SInt16 *)output frames:(UInt32)frameCount {
    // Other threads hold the lock for microseconds only. Try two times, then give silence.
    if (pthread_mutex_trylock(&_lock) != 0) {
        usleep(200);
        if (pthread_mutex_trylock(&_lock) != 0) {
            memset(output, 0, frameCount * 4); // 4 bytes in each stereo frame
            return;
        }
    }
    BOOL idle = _prerolling || _starved || (_rate <= 0 && _targetRate <= 0);
    UInt32 filled = 0;
    if (!idle) {
        if (_rate == 1 && _targetRate == 1 && _phase == 0) {
            filled = CopyFrames(_ring, _read, _written, output, frameCount);
            _read += filled;
        } else
            filled = RenderAtRate(self, output, frameCount);
        if (filled < frameCount && _decoding && _targetRate > 0) _starved = YES;
    }
    float fade = _fade;
    pthread_cond_signal(&_wake); // there is room in the ring now
    pthread_mutex_unlock(&_lock);
    if (filled < frameCount) memset(output + 2 * filled, 0, (frameCount - filled) * 4);
    MeasureLevels(output, filled, &_levelLeft, &_levelRight);
    if (fade < 1) TAScaleSamples(output, 2 * filled, (int)(fade * 32768));
}
@end

OSStatus TAEngineRenderCallback(void *engine, AudioUnitRenderActionFlags *flags,
                                const AudioTimeStamp *time, UInt32 bus, UInt32 frameCount,
                                AudioBufferList *buffers) {
    [(__bridge TAEngine *)engine render:buffers->mBuffers[0].mData frames:frameCount];
    return noErr;
}
