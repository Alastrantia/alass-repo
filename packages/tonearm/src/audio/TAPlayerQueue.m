// The queue of TAPlayer: play a list, shuffle, edit, radio, and save the queue for the next launch.
#import "TAPlayerInternal.h"

static void Shuffle(NSMutableArray *array) {
    for (NSUInteger i = array.count; i > 1; i--)
        [array exchangeObjectAtIndex:i - 1 withObjectAtIndex:arc4random_uniform((u_int32_t)i)];
}

@implementation TAPlayer (Queue)

// A change of the queue can change the next song.
- (void)queueChanged {
    [self dropPreload];
    [self preloadNext];
    [self postChange];
}

#pragma mark play

- (void)play:(NSArray *)tracks from:(NSInteger)i source:(NSString *)source {
    if (!tracks.count) return;
    NSMutableArray *queue = [NSMutableArray array];
    for (TATrack *track in tracks)
        [queue addObject:[[TALibrary shared] intern:track]];
    _unshuffled = [queue mutableCopy];
    _source = [source copy];
    _radioSeed = nil;
    if (_shuffle) { // the chosen song comes first
        id first = queue[i];
        [queue removeObjectAtIndex:i];
        Shuffle(queue);
        [queue insertObject:first atIndex:0];
        i = 0;
    }
    _queue = queue;
    _failuresInRow = 0;
    [self loadIndex:i at:0];
}
- (void)playShuffled:(NSArray *)tracks source:(NSString *)source {
    if (!tracks.count) return;
    _shuffle = YES;
    TASetPref(@"shuffle", YES);
    [self play:tracks from:arc4random_uniform((u_int32_t)tracks.count) source:source];
}

#pragma mark shuffle

// The current song goes to the top, the others follow in a random order.
- (void)shuffleAroundCurrent:(TATrack *)track {
    _unshuffled = [_queue mutableCopy];
    [_queue removeObjectAtIndex:_index];
    Shuffle(_queue);
    [_queue insertObject:track atIndex:0];
    _index = 0;
}
- (void)restoreOrderAroundCurrent:(TATrack *)track {
    _queue = [_unshuffled mutableCopy];
    NSUInteger i = [_queue indexOfObject:track];
    if (i == NSNotFound) {
        [_queue insertObject:track atIndex:0];
        i = 0;
    }
    _index = i;
}

#pragma mark edit

- (void)insertTracks:(NSArray *)tracks at:(NSInteger)i {
    NSMutableArray *stored = [NSMutableArray array];
    for (TATrack *track in tracks)
        [stored addObject:[[TALibrary shared] intern:track]];
    [_queue insertObjects:stored
                atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(i, stored.count)]];
    [_unshuffled addObjectsFromArray:stored];
    [self queueChanged];
}
- (void)playNext:(NSArray *)tracks {
    if (!self.track)
        [self play:tracks from:0 source:nil];
    else
        [self insertTracks:tracks at:_index + 1];
}
- (void)enqueue:(NSArray *)tracks {
    if (!self.track)
        [self play:tracks from:0 source:nil];
    else
        [self insertTracks:tracks at:_queue.count];
}
// Only songs after the current one can be removed or moved.
- (void)removeAt:(NSInteger)i {
    if (i <= _index || i >= (NSInteger)_queue.count) return;
    [_unshuffled removeObject:_queue[i]];
    [_queue removeObjectAtIndex:i];
    [self queueChanged];
}
- (void)moveFrom:(NSInteger)from to:(NSInteger)to {
    if (from <= _index || to <= _index) return;
    id track = _queue[from];
    [_queue removeObjectAtIndex:from];
    [_queue insertObject:track atIndex:to];
    [self queueChanged];
}
- (void)removeUpcoming {
    [_queue removeObjectsInRange:NSMakeRange(_index + 1, _queue.count - _index - 1)];
    _unshuffled = [_queue mutableCopy];
}
- (void)clearUpcoming {
    [self removeUpcoming];
    [self queueChanged];
}

#pragma mark radio

- (void)continueWithRadio {
    if (TAPref(@"autoplay") && self.track && _repeat == TARepeatOff && !_sleepAfterSong)
        [self fetchRadio:self.track];
}
- (void)startRadio:(TATrack *)track {
    [self play:@[ track ] from:0 source:@"radio"];
    [self fetchRadio:track];
}
- (void)radioFromHere {
    if (!self.track) return;
    self.source = @"radio";
    [self removeUpcoming];
    [self dropPreload];
    _radioSeed = nil;
    [self fetchRadio:self.track];
    [self postChange];
}
// Gets songs that are similar to `seed` and adds them to the end of the queue.
- (void)fetchRadio:(TATrack *)seed {
    if (_radioBusy || [_radioSeed isEqualToString:seed.vid]) return;
    _radioBusy = YES;
    _radioSeed = seed.vid;
    TABackground(^{
        NSArray *similar = [TAYouTube radioFor:seed.vid error:NULL];
        TAMain(^{ [self addRadio:similar seed:seed]; });
    });
}
- (void)addRadio:(NSArray *)similar seed:(TATrack *)seed {
    _radioBusy = NO;
    // True if the music stopped at the end of the queue and waits for these songs.
    BOOL ranOut = self.playing && !self.waiting && _engine.position >= self.duration - 0.1;
    // The user can change to a different queue while the request runs.
    if (![self.track isEqual:seed] && ![_queue containsObject:seed]) return;
    NSMutableArray *fresh = [NSMutableArray array];
    for (TATrack *track in similar) // no song two times, and no mixes of 20 minutes or more
        if (![_queue containsObject:track] && track.duration < 1200) [fresh addObject:track];
    if (!fresh.count) {
        _radioSeed = nil;
        if (ranOut) [_engine pause];
        [self postChange];
        return;
    }
    NSInteger end = _queue.count;
    [self insertTracks:[fresh subarrayWithRange:NSMakeRange(0, MIN(fresh.count, 25u))] at:end];
    if (ranOut && _index == end - 1) [self loadIndex:end at:0];
}

#pragma mark saved queue

// Keeps at most 300 songs, from 50 songs before the current one.
- (void)saveSession {
    if (!self.track) {
        [TALibrary shared].session = nil;
        return;
    }
    NSInteger first = MAX(0, _index - 50);
    NSInteger count = MIN((NSInteger)_queue.count - first, 300);
    [TALibrary shared].session = @{
        @"queue" : [[_queue subarrayWithRange:NSMakeRange(first, count)] valueForKey:@"dict"],
        @"index" : @(_index - first),
        @"pos" : @(self.position),
        @"source" : _source ?: @""
    };
}
- (void)restoreSession {
    NSDictionary *session = [TALibrary shared].session;
    if (self.track || ![(NSArray *)session[@"queue"] count]) return;
    for (NSDictionary *dictionary in session[@"queue"])
        [_queue addObject:[[TALibrary shared] intern:[TATrack fromDict:dictionary]]];
    _unshuffled = [_queue mutableCopy];
    _index = MIN([session[@"index"] intValue], (int)_queue.count - 1);
    _resumeAt = [session[@"pos"] doubleValue];
    _source = session[@"source"];
    _loadedOnce = NO;
    [self postChange];
}
@end
