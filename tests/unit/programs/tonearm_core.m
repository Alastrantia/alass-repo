// Runs the network, YouTube and audio code of Tonearm on the Mac, without a screen and without
// sound. Each line on the standard input is a JSON list: a command and its arguments. The answer is
// one line of JSON.
#import "TAEngine.h"
#import "TAMP4.h"
#import "TAYouTubeInternal.h"
#import "dev/TestNetwork.h"

BOOL TestNetworkOffline;
int TestNetworkServer; // the port of tests/common/youtube_server.py

// ---- objects to JSON ----

static NSDictionary *DescribeTrack(TATrack *track) {
    if (!track) return nil;
    return @{
        @"id" : track.vid ?: @"",
        @"title" : track.title ?: @"",
        @"artist" : track.artist ?: @"",
        @"album" : track.album ?: @"",
        @"seconds" : @(track.duration),
        @"number" : @(track.number),
    };
}

static NSDictionary *DescribeAlbum(TAAlbum *album) {
    if (!album) return nil;
    NSMutableArray *tracks = [NSMutableArray array];
    for (TATrack *track in album.tracks)
        [tracks addObject:DescribeTrack(track)];
    return @{
        @"id" : album.browseId ?: @"",
        @"title" : album.title ?: @"",
        @"artist" : album.artist ?: @"",
        @"year" : album.year ?: @"",
        @"tracks" : tracks,
    };
}

static NSArray *DescribeList(NSArray *list) {
    NSMutableArray *result = [NSMutableArray array];
    for (id item in list)
        [result addObject:[item isKindOfClass:[TATrack class]] ? DescribeTrack(item)
                                                               : DescribeAlbum(item)];
    return result;
}

// ---- the player ----

@interface Listener : NSObject <TAEngineDelegate>
@property (nonatomic, strong) NSMutableArray *events;
@end

@implementation Listener
- (void)add:(NSString *)event stream:(TAStream *)stream {
    [_events addObject:@[ event, stream.track.vid ]];
}
- (void)engine:(TAEngine *)engine didStart:(TAStream *)stream {
    [self add:@"start" stream:stream];
}
- (void)engine:(TAEngine *)engine didFinish:(TAStream *)stream {
    [self add:@"finish" stream:stream];
}
- (void)engine:(TAEngine *)engine didFail:(TAStream *)stream {
    [self add:@"fail" stream:stream];
}
- (void)engineBufferingChanged:(TAEngine *)engine {
}
@end

static TAStream *StreamOf(NSString *vid) {
    TATrack *track = [TATrack new];
    track.vid = track.title = vid;
    return [[TAStream alloc] initWithTrack:track];
}

static void RunLoop(double seconds) {
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

// Take `seconds` of sound from the player, as fast as possible.
static void Pull(TAEngine *engine, double seconds, NSMutableData *sound) {
    enum { Frames = 1024, Channels = 2 };
    SInt16 samples[Frames * Channels];
    int blocks = seconds * 44100 / Frames;
    for (int i = 0; i < blocks; i++) {
        for (int waited = 0; engine.buffering && waited < 500; waited++)
            RunLoop(.01);
        [engine render:samples frames:Frames];
        [sound appendBytes:samples length:sizeof samples];
        if (i % 20 == 0) RunLoop(.002);
    }
}

// Play the first song and do the steps, for example ["pull", 5]. The sound goes to a file with
// 16-bit stereo samples.
static NSDictionary *Play(NSString *vid, NSArray *steps, NSString *file) {
    TAEngine *engine = [TAEngine new];
    Listener *listener = [Listener new];
    listener.events = [NSMutableArray array];
    engine.delegate = listener;
    engine.offline = YES;
    NSMutableData *sound = [NSMutableData data];
    NSMutableArray *positions = [NSMutableArray array];
    [engine play:StreamOf(vid) at:0];
    for (NSArray *step in steps) {
        NSString *name = step[0];
        id value = step.count > 1 ? step[1] : nil;
        if ([name isEqual:@"pull"]) {
            Pull(engine, [value doubleValue], sound);
        } else if ([name isEqual:@"seek"]) {
            [engine seek:[value doubleValue]];
        } else if ([name isEqual:@"pause"]) {
            [engine pause];
        } else if ([name isEqual:@"resume"]) {
            [engine resume];
        } else if ([name isEqual:@"next"]) {
            TAStream *next = StreamOf(value);
            engine.next = next;
            [next start];
        } else if ([name isEqual:@"equalizer"]) {
            engine.eqPreset = [value intValue];
        } else if ([name isEqual:@"wait"]) {
            RunLoop([value doubleValue]);
        }
        [positions addObject:@(engine.position)];
    }
    RunLoop(.05); // for the last events
    [sound writeToFile:file atomically:YES];
    NSString *current = engine.current.track.vid ?: @"";
    [engine stop];
    return @{@"events" : listener.events, @"positions" : positions, @"current" : current};
}

// ---- the MP4 parser ----

// Reads all segments of a file. Damaged files must give null and not stop the program.
static NSDictionary *ReadMP4(NSData *file) {
    TAMP4Index index = {0};
    NSData *cookie = nil;
    if (!TAMP4ReadIndex(file, &index, &cookie)) return nil;
    NSMutableArray *counts = [NSMutableArray array];
    for (int i = 0; i < index.count; i++) {
        TASegmentEntry entry = index.entries[i];
        if (entry.offset > file.length || entry.size > file.length - entry.offset) break;
        // A copy, so that the address sanitizer sees each read after the end.
        NSData *part = [NSData dataWithBytes:(const char *)file.bytes + entry.offset
                                      length:entry.size];
        [counts addObject:@(TAMP4ReadSegment(part).count)];
    }
    free(index.entries);
    return @{
        @"seconds" : @(index.duration),
        @"rate" : @(index.format.mSampleRate),
        @"channels" : @(index.format.mChannelsPerFrame),
        @"packets" : counts,
    };
}

// Change random bytes and cut the file at random places, and read it each time.
static int ReadDamagedMP4(NSData *file, int count) {
    srandom(1); // always the same damage
    int accepted = 0;
    for (int i = 0; i < count; i++) {
        @autoreleasepool {
            NSMutableData *damaged = [file mutableCopy];
            for (int k = random() % 8; k >= 0; k--)
                ((uint8_t *)damaged.mutableBytes)[random() % MIN(damaged.length, 900)] = random();
            if (i % 3 == 0) damaged.length = random() % 1200;
            // An exact allocation for the address sanitizer
            if (ReadMP4([NSData dataWithBytes:damaged.bytes length:damaged.length])) accepted++;
        }
    }
    return accepted;
}

// ---- commands ----

static id Run(NSArray *command) {
    NSString *name = command[0];
    id value = command.count > 1 ? command[1] : nil;
    NSError *error = nil;
    if ([name isEqual:@"clock"]) return TAClock([value doubleValue]);
    if ([name isEqual:@"seconds"]) return @(TASecondsFromClock(value));
    if ([name isEqual:@"video"]) return [TAYouTube videoIdFromText:value];
    if ([name isEqual:@"playlist"]) return [TAYouTube playlistIdFromText:value];
    if ([name isEqual:@"offline"]) {
        TestNetworkOffline = [value boolValue];
        return value;
    }
    if ([name isEqual:@"search"]) {
        NSString *more = nil;
        NSArray *found = [TAYouTube search:value
                                      kind:[command[2] intValue]
                                      more:&more
                                     error:&error];
        return found ? DescribeList(found) : error.localizedDescription;
    }
    if ([name isEqual:@"suggest"]) return [TAYouTube suggest:value];
    if ([name isEqual:@"page"]) return DescribeAlbum([TAYouTube page:value error:&error]);
    if ([name isEqual:@"radio"]) return DescribeList([TAYouTube radioFor:value error:&error]);
    if ([name isEqual:@"lyrics"]) return [TAYouTube lyricsFor:value];
    if ([name isEqual:@"chart"]) return DescribeAlbum([TAYouTube chart]);
    if ([name isEqual:@"resolve"]) {
        TAStreamInfo *info = [TAYouTube resolve:value attempt:0 error:&error];
        return info
                   ? @{@"length" : @(info.length)}
                   : @{@"error" : error.localizedDescription ?: @""};
    }
    if ([name isEqual:@"song row"]) return DescribeTrack([TAYouTube trackFromListItem:value]);
    if ([name isEqual:@"album row"]) return DescribeAlbum([TAYouTube albumFromListItem:value]);
    if ([name isEqual:@"queue row"]) return DescribeTrack([TAYouTube trackFromPanel:value]);
    if ([name isEqual:@"mp4"]) return ReadMP4([NSData dataWithContentsOfFile:value]);
    if ([name isEqual:@"damaged mp4"])
        return @(ReadDamagedMP4([NSData dataWithContentsOfFile:value], [command[2] intValue]));
    if ([name isEqual:@"play"]) return Play(value, command[2], command[3]);
    return @"unknown command";
}

int main(void) {
    TestNetworkServer = atoi(getenv("ALASS_SERVER") ?: "0");
    size_t capacity = 0;
    char *line = NULL;
    while (getline(&line, &capacity, stdin) > 0) {
        @autoreleasepool {
            NSData *text = [NSData dataWithBytes:line length:strlen(line)];
            NSArray *command = [NSJSONSerialization JSONObjectWithData:text options:0 error:NULL];
            id answer = @[ Run(command) ?: [NSNull null] ];
            NSData *json = [NSJSONSerialization dataWithJSONObject:answer options:0 error:NULL];
            printf("%.*s\n", (int)json.length, (const char *)json.bytes);
            fflush(stdout);
        }
    }
}
