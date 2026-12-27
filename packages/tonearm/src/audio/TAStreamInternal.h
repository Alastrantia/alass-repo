// The state of TAStream, shared by TAStream.m and TAStreamLoader.m.
#import "TAStream.h"

@interface TAStream () {
    TATrack *_track;
    NSCondition *_condition; // guards the state below; signals each change
    TAStreamInfo *_info;     // where YouTube has the audio
    TASegmentEntry *_entries;
    int _count;       // number of entries
    int _wanted;      // the segment that the listener needs next
    int _loadedCount; // number of entries in the file
    int _file;        // file descriptor, or -1
    BOOL _started;
    TAHTTP *_request; // the download in progress, so that cancel can stop it
    TAStreamState _state;
    NSError *_error;
    double _duration;
    BOOL _headerReady;
    AudioStreamBasicDescription _format;
    NSData *_cookie;
    double _loudness;
    NSString *_path;
}
+ (NSString *)newPartPath:(NSString *)vid; // a file for a download that is not complete
- (void)failWithError:(NSError *)error;
@end

@interface TAStream (Loader)
- (void)run; // the thread of the stream
@end
