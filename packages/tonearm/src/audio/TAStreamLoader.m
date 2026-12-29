// The thread of a TAStream. It opens a complete file from disk, or it loads the song from YouTube
// with range requests into a part file.
#import "TAStreamInternal.h"
#include <fcntl.h>
#include <unistd.h>

#define FIRST_FETCH 190000   // bytes: the header and the first ~10 s of most songs
#define LARGE_HEADER 1500000 // bytes: enough for the index of a very long mix
#define SMALL_REQUEST 330000 // bytes: while someone waits for the audio
#define LARGE_REQUEST 900000 // bytes: when the next segment is already there

@implementation TAStream (Loader)

- (void)run {
    @autoreleasepool {
        [[NSThread currentThread] setName:@"tonearm.stream"];
        if ([self openSavedFile]) return;
        NSError *lastError = nil;
        // A stream URL works only from the address that asked for it, and it can answer 403. A new
        // URL repairs that.
        for (int attempt = 0; attempt < 4; attempt++) {
            if (self.state == TAStreamCancelled) return;
            if (attempt) [NSThread sleepForTimeInterval:attempt * 0.7];
            @autoreleasepool {
                NSError *error = nil;
                _info = [TAYouTube resolve:_track.vid attempt:attempt error:&error];
                if (_info) {
                    _loudness = _info.loudness;
                    _track.loudness = _info.loudness;
                    if ([self download:&error]) return;
                }
                if (error) lastError = error;
                TALog(@"%@ attempt %d: %@", _track.vid, attempt, error.localizedDescription);
                // The error domain "Tonearm" means that YouTube said no. The network is not the
                // cause, so stop. But a new try can help if YouTube takes the app for a bot.
                if (!_info && [error.domain isEqualToString:@"Tonearm"] && attempt >= 1 &&
                    error.code != TAYouTubeSaysBot)
                    break;
            }
        }
        [self failWithError:lastError];
    }
}

#pragma mark from disk

// Uses the permanent file or the cache file, if one is complete. Deletes a damaged file.
- (BOOL)openSavedFile {
    NSFileManager *fileManager = [NSFileManager defaultManager];
    for (NSString *path in @[ [TAStream songPath:_track.vid], [TAStream cachePath:_track.vid] ]) {
        if (![fileManager fileExistsAtPath:path]) continue;
        if ([self openComplete:path]) {
            // trimCache deletes the oldest files first, so mark this one as new.
            [fileManager setAttributes:@{NSFileModificationDate : [NSDate date]}
                          ofItemAtPath:path
                                 error:NULL];
            return YES;
        }
        TALog(@"%@ is damaged, loading it again", path.lastPathComponent);
        [fileManager removeItemAtPath:path error:NULL];
    }
    return NO;
}
- (BOOL)openComplete:(NSString *)path {
    int file = open(path.fileSystemRepresentation, O_RDONLY);
    if (file < 0) return NO;
    NSMutableData *header = [NSMutableData dataWithLength:65536];
    ssize_t headerLength = pread(file, header.mutableBytes, header.length, 0);
    off_t size = lseek(file, 0, SEEK_END);
    header.length = headerLength > 0 ? headerLength : 0;
    if (![self readHeader:header] ||
        (uint64_t)size < _entries[_count - 1].offset + _entries[_count - 1].size) {
        close(file);
        [_condition lock];
        free(_entries);
        _entries = NULL;
        _count = 0;
        _headerReady = NO;
        [_condition unlock];
        return NO;
    }
    [_condition lock];
    _file = file;
    _path = path;
    _loadedCount = _count;
    for (int i = 0; i < _count; i++)
        _entries[i].loaded = YES;
    _state = TAStreamDone;
    [_condition broadcast];
    [_condition unlock];
    return YES;
}
// Reads the index of the file and publishes it.
- (BOOL)readHeader:(NSData *)data {
    TAMP4Index index;
    NSData *cookie = nil;
    if (!TAMP4ReadIndex(data, &index, &cookie)) return NO;
    [_condition lock];
    _entries = index.entries;
    _count = index.count;
    _duration = index.duration;
    _format = index.format;
    _cookie = cookie;
    _headerReady = YES;
    [_condition broadcast];
    [_condition unlock];
    return YES;
}

#pragma mark from YouTube

// One range request. Blocks. Returns exactly `length` bytes, or nil.
- (NSData *)fetchFrom:(uint64_t)from length:(uint64_t)length error:(NSError **)error {
    NSMutableURLRequest *request =
        [NSMutableURLRequest requestWithURL:[NSURL URLWithString:_info.url]
                                cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                            timeoutInterval:20];
    [request setValue:_info.userAgent forHTTPHeaderField:@"User-Agent"];
    [request setValue:[NSString stringWithFormat:@"bytes=%llu-%llu", from, from + length - 1]
        forHTTPHeaderField:@"Range"];
    request.HTTPShouldHandleCookies = NO;
    dispatch_semaphore_t finished = dispatch_semaphore_create(0);
    __block NSData *body;
    __block NSError *networkError;
    __block int status = 0;
    TAHTTP *http = [TAHTTP send:request
                           done:^(NSData *data, NSHTTPURLResponse *response, NSError *failure) {
                               body = data;
                               networkError = failure;
                               status = (int)response.statusCode;
                               dispatch_semaphore_signal(finished);
                           }];
    [_condition lock];
    _request = http;
    BOOL cancelled = _state == TAStreamCancelled;
    [_condition unlock];
    if (cancelled) [http cancel];
    dispatch_semaphore_wait(finished, DISPATCH_TIME_FOREVER);
    [_condition lock];
    _request = nil;
    [_condition unlock];
    if (body && status == 206 && body.length == length) return body;
    // A server can ignore the range and send the whole file.
    if (body && status == 200 && from == 0 && body.length >= length)
        return [body subdataWithRange:NSMakeRange(0, (NSUInteger)length)];
    if (error)
        *error =
            networkError
                ?: TAError(status == 403
                               ? Tr(@"YouTube refused this stream (403).")
                               : [NSString
                                     stringWithFormat:Tr(@"The stream answered with %d."), status]);
    return nil;
}
// Writes the data into the file and marks the segments that are now complete.
- (BOOL)store:(NSData *)data at:(uint64_t)offset {
    if (pwrite(_file, data.bytes, data.length, (off_t)offset) != (ssize_t)data.length) return NO;
    [_condition lock];
    for (int i = 0; i < _count; i++)
        if (!_entries[i].loaded && _entries[i].offset >= offset &&
            _entries[i].offset + _entries[i].size <= offset + data.length) {
            _entries[i].loaded = YES;
            _loadedCount++;
        }
    [_condition broadcast];
    [_condition unlock];
    return YES;
}
- (BOOL)createPartFile:(NSError **)error {
    NSString *part = [TAStream newPartPath:_track.vid];
    _file = open(part.fileSystemRepresentation, O_RDWR | O_CREAT | O_TRUNC, 0644);
    if (_file < 0) {
        if (error) *error = TAError(Tr(@"The phone's storage is full."));
        return NO;
    }
    [_condition lock];
    _path = part;
    [_condition unlock];
    return YES;
}
// The header and the first segments come in one request, so that the first note needs only one
// round trip.
- (BOOL)downloadHeader:(NSError **)error {
    uint64_t length = MIN((uint64_t)_info.length, FIRST_FETCH);
    NSData *data = [self fetchFrom:0 length:length error:error];
    if (!data) return NO;
    if (![self readHeader:data]) { // a very long mix has a larger index
        data = [self fetchFrom:0 length:MIN((uint64_t)_info.length, LARGE_HEADER) error:error];
        if (!data) return NO;
        if (![self readHeader:data]) {
            if (error) *error = TAError(Tr(@"This song has an unknown format."));
            return NO;
        }
    }
    if (![self store:data at:0]) {
        if (error) *error = TAError(Tr(@"The phone's storage is full."));
        return NO;
    }
    return YES;
}
// The next range of missing segments, from the wanted segment on. Call it with the lock. NO if
// nothing is missing.
- (BOOL)findMissingRange:(uint64_t *)from length:(uint64_t *)length {
    int first = -1;
    for (int k = 0; k < _count; k++) {
        int i = (_wanted + k) % _count;
        if (!_entries[i].loaded) {
            first = i;
            break;
        }
    }
    if (first < 0) return NO;
    int end = first;
    uint64_t total = 0;
    // A small request while someone waits for the audio.
    uint64_t limit = _entries[MIN(_wanted, _count - 1)].loaded ? LARGE_REQUEST : SMALL_REQUEST;
    while (end < _count && !_entries[end].loaded &&
           (total == 0 || total + _entries[end].size <= limit))
        total += _entries[end++].size;
    *from = _entries[first].offset;
    *length = total;
    return YES;
}
// The complete part file becomes the cache file.
- (BOOL)finishPartFile:(NSError **)error {
    NSString *cached = [TAStream cachePath:_track.vid];
    [[NSFileManager defaultManager] removeItemAtPath:cached error:NULL];
    fsync(_file);
    BOOL moved = [[NSFileManager defaultManager] moveItemAtPath:_path toPath:cached error:error];
    if (!moved) return NO;
    [_condition lock];
    _path = cached;
    _state = TAStreamDone;
    [_condition broadcast];
    [_condition unlock];
    return YES;
}
// Loads all missing parts. YES if the file is complete or the stream is cancelled.
- (BOOL)download:(NSError **)error {
    if (_file < 0 && ![self createPartFile:error]) return NO;
    if (!_headerReady && ![self downloadHeader:error]) return NO;
    int failures = 0;
    NSError *fatal = nil; // a strong variable, so that the error survives the autorelease pool
    BOOL complete = NO;
    while (!fatal && !complete)
        @autoreleasepool {
            [_condition lock];
            if (_state == TAStreamCancelled) {
                [_condition unlock];
                return YES;
            }
            uint64_t from, length;
            BOOL missing = [self findMissingRange:&from length:&length];
            [_condition unlock];
            if (!missing) {
                complete = YES;
                continue;
            }
            NSError *fetchError = nil;
            NSData *data = [self fetchFrom:from length:length error:&fetchError];
            if (data) {
                failures = 0;
                if (![self store:data at:from])
                    fatal = TAError(Tr(@"The phone's storage is full."));
                continue;
            }
            // Try a network error again: 4 times, with a longer wait each time.
            if ([fetchError.domain isEqualToString:NSURLErrorDomain] &&
                fetchError.code != NSURLErrorCancelled && ++failures < 5)
                [NSThread sleepForTimeInterval:failures];
            else
                fatal = fetchError;
        }
    if (fatal) {
        if (error) *error = fatal;
        return NO;
    }
    return [self finishPartFile:error];
}
@end
