// The download queue. It gets one song at a time through TAStream and keeps the file.
// The queue is saved in the user defaults, so the app continues it after a restart.
#import "TALibrary.h"
#import "TAStream.h"

static const NSTimeInterval kPollInterval = 0.4; // how often the app looks at the active download
static const NSTimeInterval kRetryDelay = 10;    // wait after a network error
static const int kMostFailures = 6;              // network errors in a row before the queue stops

@implementation TADownloads {
    NSMutableArray *_queue; // TATrack; the first one is the active download
    TAStream *_active;
    NSTimer *_timer;
    UIBackgroundTaskIdentifier _backgroundTask; // keeps the app alive while it downloads
    int _failures;
}

+ (TADownloads *)shared {
    static TADownloads *downloads;
    if (!downloads) {
        downloads = [TADownloads new];
        downloads->_queue = [NSMutableArray array];
        downloads->_backgroundTask = UIBackgroundTaskInvalid;
    }
    return downloads;
}

- (int)pending {
    return (int)_queue.count;
}

- (float)progress:(TATrack *)track {
    if (![_queue containsObject:track]) return -1;
    return [_active.track isEqual:track] ? _active.loaded : 0;
}

- (void)download:(NSArray *)tracks {
    for (TATrack *candidate in tracks) {
        TATrack *track = [[TALibrary shared] intern:candidate];
        if (!track.downloaded && ![_queue containsObject:track]) [_queue addObject:track];
    }
    [self savePending];
    [self post:nil];
    [self step];
}

- (void)resumePending {
    NSMutableArray *tracks = [NSMutableArray array];
    for (NSString *vid in [[NSUserDefaults standardUserDefaults] arrayForKey:@"pendingDownloads"]) {
        TATrack *track = [[TALibrary shared] track:vid];
        if (track) [tracks addObject:track];
    }
    if (tracks.count) [self download:tracks];
}

- (void)savePending {
    [[NSUserDefaults standardUserDefaults] setObject:[_queue valueForKey:@"vid"]
                                              forKey:@"pendingDownloads"];
}

// Tell the screens that one track changed (or the whole queue, with nil).
- (void)post:(TATrack *)track {
    [[NSNotificationCenter defaultCenter] postNotificationName:TADownloadsChanged
                                                        object:nil
                                                      userInfo:track ? @{@"id" : track.vid} : nil];
}

- (void)cancel:(TATrack *)track {
    if (![_queue containsObject:track]) return;
    if ([_active.track isEqual:track]) {
        [_active cancel];
        _active = nil;
    }
    [_queue removeObject:track];
    [self savePending];
    [self post:nil];
    [self step];
}

- (void)deleteFile:(TATrack *)track {
    [[NSFileManager defaultManager] removeItemAtPath:[TAStream songPath:track.vid] error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:[TAStream cachePath:track.vid] error:NULL];
    if (track.downloaded) {
        track.downloaded = NO;
        [[TALibrary shared] changed];
    }
    [self post:track];
}

- (void)stop {
    [_timer invalidate];
    _timer = nil;
    if (_backgroundTask == UIBackgroundTaskInvalid) return;
    [[UIApplication sharedApplication] endBackgroundTask:_backgroundTask];
    _backgroundTask = UIBackgroundTaskInvalid;
}

// Start the next download if none is active. With an empty queue, stop the timer and the
// background task.
- (void)step {
    if (!_queue.count) {
        [self stop];
        return;
    }
    if (_backgroundTask == UIBackgroundTaskInvalid)
        _backgroundTask =
            [[UIApplication sharedApplication] beginBackgroundTaskWithExpirationHandler:^{
                [[UIApplication sharedApplication] endBackgroundTask:_backgroundTask];
                _backgroundTask = UIBackgroundTaskInvalid;
            }];
    if (!_active) {
        _active = [[TAStream alloc] initWithTrack:_queue[0]];
        [_active start];
        [TACovers pin:_queue[0]];
    }
    if (!_timer)
        _timer = [NSTimer scheduledTimerWithTimeInterval:kPollInterval
                                                  target:self
                                                selector:@selector(tick)
                                                userInfo:nil
                                                 repeats:YES];
}

- (void)tick {
    if (!_active) {
        [self step];
        return;
    }
    if (_active.state == TAStreamLoading) {
        [self post:_active.track];
        return;
    }
    if (_active.state == TAStreamDone && [_active keep])
        [self finishActive];
    else if ([self dropFailedActive])
        return; // no network: do not start the next download immediately
    [self step];
}

// The file is complete and kept: mark the track as downloaded.
- (void)finishActive {
    TATrack *track = _active.track;
    TATrack *stored = [[TALibrary shared] intern:track];
    stored.downloaded = YES;
    if (_active.duration) stored.duration = (int)(_active.duration + 0.5);
    _failures = 0;
    [_queue removeObject:track];
    [self savePending];
    _active = nil;
    [[TALibrary shared] changed];
    [self post:track];
}

// Remove the failed download. After a network error, the track goes to the end of the queue and
// the queue pauses. Returns YES for a network error.
- (BOOL)dropFailedActive {
    TATrack *track = _active.track;
    NSError *error = _active.error;
    _active = nil;
    BOOL offline = [error.domain isEqualToString:NSURLErrorDomain];
    TALog(@"download of %@ failed: %@", track.title, error.localizedDescription);
    [_queue removeObject:track];
    if (offline && ++_failures < kMostFailures) [_queue addObject:track]; // comes round again
    [self savePending];
    [self post:track];
    if (!offline) return NO;
    [_timer invalidate];
    _timer = nil;
    if (_failures < kMostFailures)
        [self performSelector:@selector(step) withObject:nil afterDelay:kRetryDelay];
    else { // give up until the user or the next start of the app continues
        _failures = 0;
        [self stop];
    }
    return YES;
}

static unsigned long long FolderSize(NSString *folder) {
    unsigned long long total = 0;
    NSFileManager *files = [NSFileManager defaultManager];
    for (NSString *name in [files contentsOfDirectoryAtPath:folder error:NULL]) {
        NSString *path = [folder stringByAppendingPathComponent:name];
        total += [files attributesOfItemAtPath:path error:NULL].fileSize;
    }
    return total;
}

+ (unsigned long long)bytesUsed {
    return FolderSize(TADocs(@"Music"));
}

+ (unsigned long long)cacheBytes {
    return FolderSize(TACaches(@"Stream")) + FolderSize(TACaches(@"Covers")) +
           FolderSize(TACaches(@"Flow"));
}

+ (void)clearCache {
    [TAStream trimCache:0 keep:nil];
    [[NSFileManager defaultManager] removeItemAtPath:TACaches(@"Covers") error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:TACaches(@"Flow") error:NULL];
    TACaches(@"Covers/x"); // TACaches makes the parent folders, so this makes Covers again
}
@end
