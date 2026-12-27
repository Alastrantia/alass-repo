// The volume keys and the media volume. iOS gives the keys to the ringer unless sound plays at
// that moment. In a music app, they must always change the music volume.
#import "TACore.h"
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>

// Private methods of iOS 6 (AVSystemController and UIApplication).
@interface NSObject (TAPrivate)
+ (id)sharedAVSystemController;
- (BOOL)changeVolumeBy:(float)delta forCategory:(NSString *)category;
- (BOOL)getVolume:(float *)volume forCategory:(NSString *)category;
- (BOOL)setVolumeTo:(float)volume forCategory:(NSString *)category;
- (void)setWantsVolumeButtonEvents:(BOOL)on;
@end

static NSString *const kCategory = @"Audio/Video"; // the media volume
int gVolumePresses;                                // for the tests, dev/Commands.m
NSString *const TAVolumeChanged = @"TAVolumeChanged";

@interface TAVolume : NSObject
@end
@implementation TAVolume {
    float _delta; // the volume change for each step while a key is down
}

static id SystemController(void) {
    Class controllerClass = NSClassFromString(@"AVSystemController");
    return [controllerClass respondsToSelector:@selector(sharedAVSystemController)]
               ? [controllerClass sharedAVSystemController]
               : nil;
}
// While iOS starts the audio hardware, a question about the volume can take 0.5 s. So this queue
// asks iOS, and the main thread uses the last answer.
static dispatch_queue_t VolumeQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("volume", DISPATCH_QUEUE_SERIAL); });
    return queue;
}

static float sLastVolume = 0.6;
static BOOL sSetIsWaiting; // a drag gives many values, but only the newest one is important

float TAVolumeNow(void) {
    return sLastVolume;
}

void TASetVolume(float volume) {
    sLastVolume = volume;
    if (sSetIsWaiting) return;
    sSetIsWaiting = YES;
    dispatch_async(VolumeQueue(), ^{
        sSetIsWaiting = NO;
        if ([SystemController() respondsToSelector:@selector(setVolumeTo:forCategory:)])
            [SystemController() setVolumeTo:sLastVolume forCategory:kCategory];
    });
}

// One object lives as long as the app. +load makes it, so that no other file has to start it.
+ (void)load {
    dispatch_async(dispatch_get_main_queue(), ^{
        __unused static TAVolume *volume;
        volume = [TAVolume new];
    });
}
- (instancetype)init {
    if ((self = [super init]) &&
        [UIApplication instancesRespondToSelector:@selector(setWantsVolumeButtonEvents:)] &&
        [SystemController() respondsToSelector:@selector(changeVolumeBy:forCategory:)]) {
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        void (^observe)(NSString *, SEL) = ^(NSString *name, SEL selector) {
            [center addObserver:self selector:selector name:name object:nil];
        };
        observe(@"_UIApplicationVolumeUpButtonDownNotification", @selector(up));
        observe(@"_UIApplicationVolumeDownButtonDownNotification", @selector(down));
        observe(@"_UIApplicationVolumeUpButtonUpNotification", @selector(end));
        observe(@"_UIApplicationVolumeDownButtonUpNotification", @selector(end));
        observe(UIApplicationDidBecomeActiveNotification, @selector(front));
        observe(UIApplicationWillResignActiveNotification, @selector(away));
        [self front];
    }
    [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(moved)
               name:@"AVSystemController_SystemVolumeDidChangeNotification"
             object:nil];
    // Each speaker has its own volume, so a route change is a volume change too.
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(moved)
                                                 name:AVAudioSessionRouteChangeNotification
                                               object:nil];
    [self moved];
    return self;
}
- (void)moved {
    dispatch_async(VolumeQueue(), ^{
        float volume = sLastVolume;
        if ([SystemController() respondsToSelector:@selector(getVolume:forCategory:)])
            [SystemController() getVolume:&volume forCategory:kCategory];
        TAMain(^{
            sLastVolume = volume;
            [[NSNotificationCenter defaultCenter] postNotificationName:TAVolumeChanged object:nil];
        });
    });
}
- (void)front {
    [[UIApplication sharedApplication] setWantsVolumeButtonEvents:YES];
}
// Outside the app, iOS handles the keys as usual.
- (void)away {
    [self end];
    [[UIApplication sharedApplication] setWantsVolumeButtonEvents:NO];
}
- (void)up {
    [self start:1 / 16.0f]; // the volume has 16 steps
}
- (void)down {
    [self start:-1 / 16.0f];
}
// One step now. If the key stays down, more steps follow after 0.45 s, then each 0.12 s.
- (void)start:(float)delta {
    [self end];
    _delta = delta;
    gVolumePresses++;
    [self step];
    [self performSelector:@selector(hold) withObject:nil afterDelay:0.45];
}
- (void)hold {
    [self step];
    [self performSelector:@selector(hold) withObject:nil afterDelay:0.12];
}
- (void)step {
    float delta = _delta;
    dispatch_async(VolumeQueue(),
                   ^{ [SystemController() changeVolumeBy:delta forCategory:kCategory]; });
}
- (void)end {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
}
@end
