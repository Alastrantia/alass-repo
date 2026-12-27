#include "media_time.h"
#include "stack.h"
#include <mach/mach_time.h>

static const double SampleRate = 44100; // iOS 6 always uses this rate
static const int SamplesInPacket = 1024;
static const double MaximumDelay = .04; // seconds. A longer delay is a gap in the music.

uint32_t MediaClockNext(MediaClock *clock, double now) {
    if (!clock->isRunning) *clock = (MediaClock){.isRunning = true, .startTime = now};
    double realSamples = (now - clock->startTime) * SampleRate;
    if (realSamples - clock->samples > MaximumDelay * SampleRate) clock->samples = realSamples;
    uint32_t time = (uint32_t)clock->samples;
    clock->samples += SamplesInPacket;
    return time;
}

static double Now(void) {
    static mach_timebase_info_data_t base;
    if (!base.denom) mach_timebase_info(&base);
    return mach_absolute_time() * (double)base.numer / base.denom / 1e9;
}

// iOS sends all music from one thread, so this needs no lock.
static void CorrectTime(MediaPacket *packet) {
    static MediaClock clock;
    if (packet->sbcFrames) return; // only AAC: AirPods do not use SBC with iOS
    uint32_t time = MediaClockNext(&clock, Now());
    for (int i = 0; i < 4; i++)
        packet->time[i] = time >> (24 - 8 * i);
}

bool MediaTimeStart(void) {
    return StackChangeMedia(CorrectTime);
}
