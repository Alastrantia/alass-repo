// The public side of TAStream: the cache files, the state, and the segments for the decoder.
// TAStreamLoader.m fills the file.
#import "TAStreamInternal.h"
#include <libkern/OSAtomic.h>
#include <unistd.h>

@implementation TAStream

+ (NSString *)songPath:(NSString *)vid {
    return TADocs([NSString stringWithFormat:@"Music/%@.m4a", vid]);
}
+ (NSString *)cachePath:(NSString *)vid {
    return TACaches([NSString stringWithFormat:@"Stream/%@.m4a", vid]);
}
// Two streams can load the same song at the same time (one plays it, one downloads it). Thus each
// stream gets a part file of its own.
+ (NSString *)newPartPath:(NSString *)vid {
    static volatile int32_t count;
    int number = OSAtomicIncrement32(&count);
    return TACaches([NSString stringWithFormat:@"Stream/%@-%d.part", vid, number]);
}
// Deletes the oldest cache files until the total is at most `maxBytes`. Never deletes the files of
// `vid`.
+ (void)trimCache:(unsigned long long)maxBytes keep:(NSString *)vid {
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSString *folder = [self cachePath:@"x"].stringByDeletingLastPathComponent;
    NSMutableArray *files = [NSMutableArray array]; // each entry: date, path, size
    unsigned long long total = 0;
    for (NSString *name in [fileManager contentsOfDirectoryAtPath:folder error:NULL]) {
        NSString *path = [folder stringByAppendingPathComponent:name];
        NSDictionary *attributes = [fileManager attributesOfItemAtPath:path error:NULL];
        if (!attributes || (vid && [name hasPrefix:vid])) continue;
        // A part file younger than one hour can be a download that runs.
        if ([name hasSuffix:@".part"] &&
            -[attributes.fileModificationDate timeIntervalSinceNow] < 3600)
            continue;
        total += attributes.fileSize;
        [files addObject:@[ attributes.fileModificationDate, path, @(attributes.fileSize) ]];
    }
    [files sortUsingComparator:^NSComparisonResult(id a, id b) { return [a[0] compare:b[0]]; }];
    for (NSArray *file in files) {
        if (total <= maxBytes && ![file[1] hasSuffix:@".part"]) continue; // old parts always go
        [fileManager removeItemAtPath:file[1] error:NULL];
        total -= [file[2] unsignedLongLongValue];
    }
}

- (instancetype)initWithTrack:(TATrack *)track {
    if ((self = [super init])) {
        _track = track;
        _condition = [NSCondition new];
        _file = -1;
        _loudness = track.loudness;
    }
    return self;
}
- (void)dealloc {
    if (_file >= 0) close(_file);
    free(_entries);
}

#pragma mark state

- (TAStreamState)state {
    [_condition lock];
    TAStreamState state = _state;
    [_condition unlock];
    return state;
}
- (NSError *)error {
    [_condition lock];
    NSError *error = _error;
    [_condition unlock];
    return error;
}
- (double)duration {
    [_condition lock];
    double duration = _duration;
    [_condition unlock];
    return duration;
}
- (float)loaded {
    [_condition lock];
    float fraction = _state == TAStreamDone ? 1 : _count ? (float)_loadedCount / _count : 0;
    [_condition unlock];
    return fraction;
}
- (BOOL)headerReady {
    [_condition lock];
    BOOL ready = _headerReady;
    [_condition unlock];
    return ready;
}
// As YouTube does: loud songs become quieter, quiet songs stay as they are.
- (double)gain {
    return _loudness > 0 ? pow(10, -_loudness / 20) : 1;
}
- (AudioStreamBasicDescription)format {
    return _format;
}
- (NSData *)cookie {
    return _cookie;
}
- (int)segmentCount {
    return _count;
}
- (NSString *)path {
    [_condition lock];
    NSString *path = _path;
    [_condition unlock];
    return path;
}
- (void)failWithError:(NSError *)error {
    [_condition lock];
    if (_state != TAStreamCancelled && _state != TAStreamDone) {
        _state = TAStreamFailed;
        _error = error ?: TAError(Tr(@"The song could not be loaded."));
    }
    [_condition broadcast];
    [_condition unlock];
}
- (void)cancel {
    [_condition lock];
    TAHTTP *request = _request;
    if (_state != TAStreamDone) _state = TAStreamCancelled;
    [_condition broadcast];
    [_condition unlock];
    [request cancel];
}
- (void)start {
    [_condition lock];
    BOOL begin = !_started && _state == TAStreamIdle;
    _started = YES;
    if (begin) _state = TAStreamLoading;
    [_condition unlock];
    if (begin) [NSThread detachNewThreadSelector:@selector(run) toTarget:self withObject:nil];
}
- (void)prefer:(int)segment {
    [_condition lock];
    _wanted = segment;
    [_condition unlock];
}
- (BOOL)hasSegment:(int)i {
    [_condition lock];
    BOOL there = i >= 0 && i < _count && _entries[i].loaded;
    [_condition unlock];
    return there;
}
- (BOOL)waitHeader {
    [_condition lock];
    while (!_headerReady && _state != TAStreamFailed && _state != TAStreamCancelled)
        [_condition wait];
    BOOL ready = _headerReady;
    [_condition unlock];
    return ready;
}
- (int)segmentAt:(double)time start:(double *)start {
    int i = 0;
    while (i + 1 < _count && _entries[i + 1].start <= time)
        i++;
    if (start) *start = _count ? _entries[i].start : 0;
    return i;
}

#pragma mark file

- (BOOL)keep {
    [_condition lock];
    NSString *path = _path;
    BOOL done = _state == TAStreamDone;
    [_condition unlock];
    NSString *permanent = [TAStream songPath:_track.vid];
    if (!done) return NO;
    if ([path isEqualToString:permanent]) return YES;
    NSFileManager *fileManager = [NSFileManager defaultManager];
    [fileManager removeItemAtPath:permanent error:NULL];
    // The open file descriptor stays valid after the move.
    if (![fileManager moveItemAtPath:path toPath:permanent error:NULL] &&
        ![fileManager fileExistsAtPath:permanent])
        return NO;
    [_condition lock];
    _path = permanent;
    [_condition unlock];
    [[NSURL fileURLWithPath:permanent] setResourceValue:@YES
                                                 forKey:NSURLIsExcludedFromBackupKey
                                                  error:NULL];
    return YES;
}
- (TASegment *)segment:(int)i {
    if (i < 0 || i >= _count) return nil;
    [_condition lock];
    if (!_entries[i].loaded) _wanted = i;
    while (!_entries[i].loaded && _state != TAStreamFailed && _state != TAStreamCancelled)
        [_condition wait];
    BOOL there = _entries[i].loaded;
    TASegmentEntry entry = _entries[i];
    [_condition unlock];
    if (!there) return nil;
    NSMutableData *data = [NSMutableData dataWithLength:entry.size];
    if (pread(_file, data.mutableBytes, entry.size, (off_t)entry.offset) != (ssize_t)entry.size)
        return nil;
    return TAMP4ReadSegment(data);
}
@end
