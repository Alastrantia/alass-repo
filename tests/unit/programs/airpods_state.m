// Runs the logic of the AirPods tweak on the Mac and shows its state. It connects to the hub in the
// same way as SpringBoard. Each line on the standard input is a command, each line on the output is
// JSON: {"event": name of the notification, "state": all values}.
//
// Without arguments it runs only the class APPods. With the argument "springboard" it also runs
// APConnection and APMusic, with stand-ins for the Bluetooth and the music player of iOS.
#import "APConnection.h"
#import "APModel.h"
#import "APMusic.h"
#import "APPods.h"
#import "APPopup.h"
#import "APResources.h"
#import "SpringBoardPrivate.h"
#include <notify.h>

static APConnection *connection;
static NSTimeInterval timeOffset;

CFAbsoluteTime TestTime(void) {
    return [NSDate timeIntervalSinceReferenceDate] + timeOffset;
}

// ---- stand-ins for APResources.m and APPopup.m, which need UIKit ----

NSString *APText(NSString *key) {
    return key;
}

BOOL APPreference(NSString *key, BOOL standard) {
    return standard;
}

const char *const APConnect = "test.connect", *const APDisconnect = "test.disconnect";

void APPreloadImages(int product) {}

NSString *APPhoneAddress(void) {
    return @"AA:BB:CC:00:00:01";
}

static int popupCount;

@implementation APPopup
+ (void)showPods:(APPods *)pods {
    popupCount++;
}
+ (void)updateWithPods:(APPods *)pods {
}
+ (void)dismiss {
}
+ (BOOL)isVisible {
    return NO;
}
@end

// ---- stand-ins for iOS ----

static BOOL isBluetoothConnected, isPlaying, isScreenOff;
static int connectRequests, disconnectRequests;
static float volume = .5;
static NSString *deviceAddress = @"00:00:00:00:20:14";

@implementation BluetoothDevice
- (NSString *)name {
    return @"Test Pods";
}
- (NSString *)address {
    return deviceAddress;
}
- (unsigned)connectedServices {
    return BluetoothServiceMusic;
}
- (void)disconnect {
    disconnectRequests++;
}
@end

@implementation BluetoothManager
+ (BluetoothManager *)sharedInstance {
    static BluetoothManager *shared;
    return shared = shared ?: [self new];
}
- (NSArray *)pairedDevices {
    return @[ [BluetoothDevice new] ];
}
- (NSArray *)connectedDevices {
    return isBluetoothConnected ? self.pairedDevices : @[];
}
- (void)connectDevice:(BluetoothDevice *)device {
    connectRequests++;
}
@end

@implementation SBMediaController
+ (SBMediaController *)sharedInstance {
    static SBMediaController *shared;
    return shared = shared ?: [self new];
}
- (BOOL)isPlaying {
    return isPlaying;
}
- (BOOL)play {
    isPlaying = YES;
    [connection playbackDidChange];
    return YES;
}
- (BOOL)pause {
    isPlaying = NO;
    [connection playbackDidChange];
    return YES;
}
- (float)volume {
    return volume;
}
- (void)setVolume:(float)newVolume {
    volume = newVolume;
}
- (void)_nowPlayingAppIsPlayingDidChange {
}
@end

@implementation SBAwayController
+ (SBAwayController *)sharedAwayController {
    static SBAwayController *shared;
    return shared = shared ?: [self new];
}
- (BOOL)isLocked {
    return isScreenOff;
}
- (BOOL)isDimmed {
    return isScreenOff;
}
@end

// ---- the state as JSON ----

static NSArray *Battery(APBatteryPart part) {
    APBattery battery = [APPods.shared battery:part];
    if (!battery.isKnown) return @[];
    return @[ @(battery.level), @(battery.isConnected), @(battery.isCharging) ];
}

static NSDictionary *State(void) {
    APPods *pods = APPods.shared;
    NSMutableDictionary *settings = [NSMutableDictionary dictionary];
    for (int setting = 0; setting < 256; setting++) {
        if ([pods hasSetting:setting])
            settings[[@(setting) stringValue]] = @([pods valueOfSetting:setting]);
    }
    return @{
        @"isOpen" : @(pods.isOpen),
        @"closeReason" : @(pods.closeReason),
        @"name" : pods.name ?: @"",
        @"address" : pods.address ?: @"",
        @"product" : @(pods.product),
        @"model" : [APModel modelWithProduct:pods.product].name ?: @"",
        @"modelNumber" : pods.modelNumber ?: @"",
        @"serialNumber" : pods.serialNumber ?: @"",
        @"firmware" : pods.firmware ?: @"",
        @"budsInEar" : @(pods.budsInEar),
        @"budsOutOfCase" : @(pods.budsOutOfCase),
        @"left" : Battery(APLeft),
        @"right" : Battery(APRight),
        @"case" : Battery(APCase),
        @"headphones" : Battery(APHeadphones),
        @"lowestLevel" : @(pods.lowestLevel),
        @"mode" : @(pods.mode),
        @"modes" : pods.modes,
        @"settings" : settings,
        @"speechLevel" : @(pods.speechLevel),
        @"source" : @(pods.source),
        @"isPlaying" : @(isPlaying),
        @"volume" : @(volume),
        @"popups" : @(popupCount),
        @"connectRequests" : @(connectRequests),
        @"disconnectRequests" : @(disconnectRequests),
    };
}

static void Print(NSString *event) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:@{@"event" : event, @"state" : State()}
                                                   options:0
                                                     error:NULL];
    printf("%.*s\n", (int)json.length, (const char *)json.bytes);
    fflush(stdout);
}

static void Run(NSString *line) {
    NSArray *words = [line componentsSeparatedByString:@" "];
    NSString *command = words[0];
    APPods *pods = APPods.shared;
    if ([command isEqual:@"open"]) {
        pods.address = words[1];
        pods.product = [APModel productOfAddress:words[1]];
        [pods openChannel];
    } else if ([command isEqual:@"hello"]) {
        [pods sayHello];
    } else if ([command isEqual:@"close"]) {
        [pods closeChannel];
    } else if ([command isEqual:@"set"]) {
        int setting = [words[1] intValue], value = [words[2] intValue];
        if (words.count > 3) {
            [pods setSetting:setting to:value second:[words[3] intValue]];
        } else {
            [pods setSetting:setting to:value];
        }
    } else if ([command isEqual:@"rename"]) {
        [pods rename:[line substringFromIndex:7]];
    } else if ([command isEqual:@"bluetooth"]) { // "on" or "off": the headphones connect
        isBluetoothConnected = [words[1] isEqual:@"on"];
        [[NSNotificationCenter defaultCenter]
            postNotificationName:@"BluetoothConnectionStatusChangedNotification"
                          object:nil];
    } else if ([command isEqual:@"play"]) {
        [[SBMediaController sharedInstance] play];
    } else if ([command isEqual:@"pause"]) {
        [[SBMediaController sharedInstance] pause];
    } else if ([command isEqual:@"screen"]) { // "on" or "off"
        isScreenOff = [words[1] isEqual:@"off"];
        if (!isScreenOff) [connection screenDidTurnOn];
    } else if ([command isEqual:@"touch"]) { // "connect" or "disconnect": a button of the app
        notify_post([words[1] isEqual:@"connect"] ? APConnect : APDisconnect);
    } else if ([command isEqual:@"later"]) {
        timeOffset += [words[1] doubleValue];
    }
    Print(@"done");
}

int main(int count, char **words) {
    @autoreleasepool {
        for (NSString *name in @[
                 APPodsDidOpen, APPodsDidClose, APPodsDidFail, APPodsDidChange,
                 APPodsBatteryDidChange, APPodsModeDidChange, APPodsEarsDidChange,
                 APPodsSpeechDidChange, APPodsSourceDidChange, APPodsDevicesDidChange
             ])
            [[NSNotificationCenter defaultCenter]
                addObserverForName:name
                            object:nil
                             queue:nil
                        usingBlock:^(NSNotification *note) { Print(note.name); }];
        BOOL hasSpringBoard = count > 1 && !strcmp(words[1], "springboard");
        APMusic *music = hasSpringBoard ? [APMusic new] : nil;
        [music start];
        connection = hasSpringBoard ? [APConnection new] : nil;
        [connection start];
        if (!hasSpringBoard) [APPods.shared start];
        NSFileHandle *input = [NSFileHandle fileHandleWithStandardInput];
        input.readabilityHandler = ^(NSFileHandle *handle) {
            NSData *data = handle.availableData;
            if (!data.length) exit(0); // the test closed the pipe
            NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            dispatch_async(dispatch_get_main_queue(), ^{
                for (NSString *line in [text componentsSeparatedByString:@"\n"])
                    if (line.length) Run(line);
            });
        };
        Print(@"started");
        [[NSRunLoop mainRunLoop] run];
    }
}
