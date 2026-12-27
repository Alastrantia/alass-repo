// The commands of Tonearm for the tests (see shared/dev/TestServer.h). Only in the test builds.
#import "dev/MacScreen.h"
#import "dev/TestServer.h"
#import "TARootNav.h"
#import "TAScreens.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/message.h>

@interface TATestCommands : NSObject
@end

static TARootNav *Root(void) {
#if TARGET_OS_MACCATALYST
    return (TARootNav *)MacScreenRoot();
#else
    return (TARootNav *)[UIApplication sharedApplication].keyWindow.rootViewController;
#endif
}

static TATabs *Tabs(void) {
    return Root().viewControllers[0];
}

// The navigation controller of the visible tab.
static UINavigationController *Tab(void) {
    for (UINavigationController *navigation in Tabs().navs)
        if (navigation.isViewLoaded && navigation.view.window && !navigation.view.hidden)
            return navigation;
    return nil;
}

// The player screen, if it is in front.
static TANowVC *PlayerScreen(void) {
    id top = Root().topViewController;
    return [top isKindOfClass:[TANowVC class]] ? top : nil;
}

static NSDictionary *PlayerState(void) {
    TAPlayer *player = [TAPlayer shared];
    TALibrary *library = [TALibrary shared];
    float left, right;
    [player.engine levels:&left right:&right];
    return @{
        @"title" : player.track.title ?: @"",
        @"artist" : player.track.artist ?: @"",
        @"id" : player.track.vid ?: @"",
        @"playing" : @(player.playing),
        @"waiting" : @(player.waiting),
        @"position" : @(player.position),
        @"duration" : @(player.duration),
        @"loaded" : @(player.loaded),
        @"level" : @(MAX(left, right)),
        @"queue" : @(player.queue.count),
        @"index" : @(player.index),
        @"shuffle" : @(player.shuffle),
        @"repeat" : @(player.repeat),
        @"equalizer" : @(player.engine.eqPreset),
        @"songs" : @(library.songs.count),
        @"albums" : @(library.albums.count),
        @"mixtapes" : @(library.playlists.count),
        @"downloaded" : [library.songs valueForKeyPath:@"@sum.downloaded"],
        @"waitingDownloads" : @([TADownloads shared].pending)
    };
}

static NSDictionary *VolumeState(void) {
    extern int gVolumePresses;
    float volume = -1;
    // AVSystemController is private. It has the volume that the side buttons change.
    id controller =
        ((id (*)(id, SEL))objc_msgSend)(NSClassFromString(@"AVSystemController"),
                                        NSSelectorFromString(@"sharedAVSystemController"));
    ((BOOL (*)(id, SEL, float *, id))objc_msgSend)(
        controller, NSSelectorFromString(@"getVolume:forCategory:"), &volume, @"Audio/Video");
    NSArray *outputs = [AVAudioSession sharedInstance].currentRoute.outputs;
    return @{
        @"volume" : @(volume),
        @"presses" : @(gVolumePresses),
        @"outputs" : [outputs valueForKey:@"portType"] ?: @[]
    };
}

static void SelectTab(NSInteger index) {
    [Root() popToRootViewControllerAnimated:NO];
    [Tabs() select:index];
}

@implementation TATestCommands

// Adds a command that gives no answer.
+ (void)on:(NSString *)name do:(void (^)(NSString *argument))block {
    [TestServer addCommand:name
                     block:^id(NSString *argument) {
                         block(argument);
                         return nil;
                     }];
}

+ (void)load {
    @autoreleasepool {
        [self addQuestions];
        [self addPlayerCommands];
        [self addScreenCommands];
#if TARGET_OS_MACCATALYST
        dispatch_async(dispatch_get_main_queue(), ^{ [self drawPlayerWithTimer]; });
#endif
    }
}

+ (void)addQuestions {
    [TestServer addCommand:@"player" block:^id(NSString *argument) { return PlayerState(); }];
    [TestServer addCommand:@"volume" block:^id(NSString *argument) { return VolumeState(); }];
    [TestServer addCommand:@"isflow"
                     block:^id(NSString *argument) {
                         id screen = Root().presentedViewController;
                         if (![screen isKindOfClass:[TACoverFlowVC class]]) return @{@"open" : @NO};
                         NSDictionary *layers = [screen valueForKey:@"_visibleLayers"];
                         NSDictionary *pictures = [screen valueForKey:@"_pictures"];
                         return @{
                             @"open" : @YES,
                             @"covers" : @(layers.count),
                             @"ready" : @(pictures.count)
                         };
                     }];
    [TestServer addCommand:@"folder" block:^id(NSString *argument) { return TADocs(@""); }];
}

+ (void)addPlayerCommands {
    [self on:@"play"
          do:^(NSString *argument) { // song N of the library
              NSArray *songs = [TALibrary shared].songs;
              [[TAPlayer shared] play:songs from:argument.integerValue source:@"songs"];
          }];
    [self on:@"toggle" do:^(NSString *argument) { [[TAPlayer shared] toggle]; }];
    [self on:@"next" do:^(NSString *argument) { [[TAPlayer shared] forward]; }];
    [self on:@"seek" do:^(NSString *argument) { [[TAPlayer shared] seek:argument.doubleValue]; }];
    [self on:@"equalizer"
          do:^(NSString *argument) { [TAPlayer shared].engine.eqPreset = argument.intValue; }];
}

+ (void)addScreenCommands {
    [self on:@"tab" do:^(NSString *argument) { SelectTab(argument.integerValue); }];
    [self on:@"search"
          do:^(NSString *argument) {
              SelectTab(0);
              [(TASearchVC *)[Tabs().navs[0] viewControllers][0] searchFor:argument];
          }];
    [self on:@"now" do:^(NSString *argument) { TAOpenNowPlaying(); }];
    [self on:@"page" do:^(NSString *argument) { [PlayerScreen() showPage:argument.intValue]; }];
    [self on:@"queue" do:^(NSString *argument) { [PlayerScreen() showQueue:argument.boolValue]; }];
    [self on:@"lyrics"
          do:^(NSString *argument) { [PlayerScreen() showLyrics:argument.boolValue]; }];
    [self on:@"back"
          do:^(NSString *argument) {
              [PlayerScreen() ? Root() : Tab() popViewControllerAnimated:YES];
          }];
    [self on:@"flow" do:^(NSString *argument) { [Root() showCoverFlow:argument.boolValue]; }];
    [self on:@"turn" // turns the cover in the centre over or back, with this speed
          do:^(NSString *argument) {
              UIViewController *screen = Root().presentedViewController;
              screen.view.layer.speed = argument.floatValue;
              BOOL isOpen = [[screen valueForKey:@"_open"] integerValue] >= 0;
              [screen performSelector:isOpen ? @selector(close) : @selector(open)];
          }];
}

#if TARGET_OS_MACCATALYST
// macOS sends no display link to a covered window. A timer drives the player screen instead.
+ (void)drawPlayerWithTimer {
    [NSTimer scheduledTimerWithTimeInterval:1 / 60.0
                                    repeats:YES
                                      block:^(NSTimer *timer) {
                                          [PlayerScreen() performSelector:@selector(tick:)
                                                               withObject:nil];
                                      }];
}
#endif

@end
