// Reads the fragmented MP4 (M4A) files that YouTube sends: the index at the start of the file, and
// the AAC packets of one segment.
#import <Foundation/Foundation.h>
#import <AudioToolbox/AudioToolbox.h>

@interface TASegment : NSObject // approximately 10 s of AAC packets
@property (nonatomic, strong) NSData *data;
@property (nonatomic) int count;
@property (nonatomic, readonly) uint32_t *offsets, *sizes; // of each packet in `data`
@end

// One segment of the file, as the index gives it.
typedef struct {
    uint64_t offset; // in the file
    uint32_t size;
    double start, duration; // seconds
    BOOL loaded;            // the bytes are in the file
} TASegmentEntry;

typedef struct {
    TASegmentEntry *entries; // the caller frees this
    int count;
    double duration; // of the song, seconds
    AudioStreamBasicDescription format;
} TAMP4Index;

// Reads "moov" and "sidx" from the start of a file. `cookie` gets the decoder configuration.
// NO if the data is incomplete or the format is unknown.
BOOL TAMP4ReadIndex(NSData *header, TAMP4Index *index, NSData **cookie);
// The packets of one segment ("moof" and "mdat"), or nil.
TASegment *TAMP4ReadSegment(NSData *data);
