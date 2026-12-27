// The correct media time for the packets of music.
//
// Each packet has a time stamp that must count samples. iOS 6 calculates it incorrectly: it adds
// about 13 for each packet, but a packet has 1024 samples. Old headphones ignore the time stamp.
// AirPods use it to continue after a gap in the music. With the time of iOS 6, all packets after
// the gap are too late, and the AirPods stay silent until the stream starts again.
#pragma once
#include <stdbool.h>
#include <stdint.h>

typedef struct {
    bool isRunning;
    double startTime; // seconds
    uint64_t samples; // the media time of the next packet, if there is no gap
} MediaClock;

// Return the media time of the packet that leaves now (in seconds).
uint32_t MediaClockNext(MediaClock *clock, double now);

// Correct all packets of music that this process sends.
bool MediaTimeStart(void);
