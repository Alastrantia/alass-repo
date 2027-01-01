#import "APConnection.h"
#import "APModel.h"
#import "APPods.h"
#import "APPopup.h"
#import "APResources.h"
#import "SpringBoardPrivate.h"
#import <notify.h>

// Right after they connect, iOS and the AirPods still set up music and calls. Wait for that.
static const NSTimeInterval OpenDelay = 1;
static const int QuickOpenTries = 6;
static const NSTimeInterval MaximumOpenPause = 30; // between two slow tries
static const NSTimeInterval MaximumOpenTime = 15;  // the hub did not tell a result
static const NSTimeInterval AnswerTime = 3;        // the AirPods need less than one second
static const int MaximumHellos = 3;
static const NSTimeInterval GoneDelay = 1;          // see devicesDidChange
static const int MaximumReconnects = 3;             // without one of these pauses
static const NSTimeInterval ReconnectPause = 600;   // after another device took them
static const NSTimeInterval BudPause = 60;          // after a bud went into the case
static const NSTimeInterval MaximumScreenWait = 30; // see showPopup

static void After(NSTimeInterval seconds, dispatch_block_t block) {
    dispatch_after(dispatch_time(0, seconds * NSEC_PER_SEC), dispatch_get_main_queue(), block);
}

@implementation APConnection {
    APPods *_pods;
    NSTimeInterval _startTime;
    NSString *_address; // the AirPods that Bluetooth reports as connected, or nil
    int _openTries;     // since the AirPods answered the last time
    int _hellos;
    BOOL _wantsPopup, _waitsForScreen;
    NSTimeInterval _connectTime;

    // To stay connected (see below)
    BOOL _isPlayingHere; // the AirPods confirmed that they play the sound of this phone
    BOOL _isGivingWay;   // we pause the music now, because another device plays
    NSTimeInterval _pauseTime, _reconnectTime;
    int _reconnects;
    BOOL _resumesMusic;
    int _resumeChecks;
}

- (void)start {
    _pods = [APPods shared];
    _startTime = CFAbsoluteTimeGetCurrent();
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    for (NSString *name in @[
             @"BluetoothAvailabilityChangedNotification",
             @"BluetoothConnectionStatusChangedNotification",
             @"BluetoothDeviceConnectSuccessNotification",
             @"BluetoothDeviceDisconnectSuccessNotification"
         ])
        [center addObserver:self selector:@selector(devicesDidChange) name:name object:nil];
    [center addObserver:self selector:@selector(channelDidOpen) name:APPodsDidOpen object:nil];
    [center addObserver:self selector:@selector(channelDidClose) name:APPodsDidClose object:nil];
    [center addObserver:self selector:@selector(channelDidFail) name:APPodsDidFail object:nil];
    [center addObserver:self
               selector:@selector(batteryDidChange)
                   name:APPodsBatteryDidChange
                 object:nil];
    [center addObserver:self
               selector:@selector(sourceDidChange)
                   name:APPodsSourceDidChange
                 object:nil];
    [center addObserver:self
               selector:@selector(otherDevicesDidChange)
                   name:APPodsDevicesDidChange
                 object:nil];
    [self observeScreen];
    [self observeRequests];
    [_pods start];
    // BluetoothManager needs some seconds after SpringBoard starts.
    [self performSelector:@selector(devicesDidChange) withObject:nil afterDelay:4];
}

// Do not show the popup only because SpringBoard started again.
- (BOOL)didJustStart {
    return CFAbsoluteTimeGetCurrent() - _startTime < 12;
}

// ---- open the channel ----

- (BluetoothDevice *)connectedAirPods {
    for (BluetoothDevice *device in [[SB(BluetoothManager) sharedInstance] connectedDevices]) {
        if ([APModel modelWithProduct:[self productOfDevice:device]]) return device;
    }
    return nil;
}

// iOS writes its list of devices again at each connection. If we cannot read it now, use the
// product that we know.
- (int)productOfDevice:(BluetoothDevice *)device {
    int product = [APModel productOfAddress:device.address];
    BOOL isKnown = [device.address isEqual:_pods.address];
    return product || !isKnown ? product : _pods.product;
}

- (void)devicesDidChange {
    BluetoothDevice *device = [self connectedAirPods];
    NSString *address = device.address;
    if (address == _address || [address isEqual:_address]) return;
    _address = address;
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:_pods
                                             selector:@selector(closeChannel)
                                               object:nil];
    if (!address) {
        _wantsPopup = _waitsForScreen = NO;
        [_pods note:@"Bluetooth: disconnected"];
        // The list of iOS can be empty for a moment. Close the channel only if they do not return.
        [_pods performSelector:@selector(closeChannel) withObject:nil afterDelay:GoneDelay];
        return;
    }
    int product = [self productOfDevice:device];
    _pods.address = address;
    _pods.name = device.name;
    _pods.product = product;
    [_pods note:[NSString stringWithFormat:@"Bluetooth: connected, product %#x", product]];
    if (_pods.isOpen) {
        [self performSelector:@selector(checkAnswer) withObject:nil afterDelay:AnswerTime];
        return;
    }

    _openTries = 0;
    _connectTime = CFAbsoluteTimeGetCurrent();
    _wantsPopup = !self.didJustStart && !_resumesMusic;
    APPreloadImages(_pods.product);
    [self openChannelAfter:OpenDelay];
    // Show the popup without batteries if the channel does not open.
    [self performSelector:@selector(showPopup) withObject:nil afterDelay:7];
}

// The AirPods can refuse the channel for a long time while they switch between devices. Without the
// channel, only the music works. So try as long as they are connected, but slower after some tries.
- (void)openChannelAfter:(NSTimeInterval)delay {
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(openChannel)
                                               object:nil];
    [self performSelector:@selector(openChannel) withObject:nil afterDelay:delay];
}

- (NSTimeInterval)pauseBeforeNextTry {
    if (_openTries < QuickOpenTries) return 1.5;
    return MIN(5 * (_openTries - QuickOpenTries + 1), MaximumOpenPause);
}

- (void)openChannel {
    if (_pods.isOpen || !_address) return;
    _openTries++;
    [_pods openChannel];
    // If BTServer starts again now, the request is lost.
    [self openChannelAfter:MAX(MaximumOpenTime, self.pauseBeforeNextTry)];
}

- (void)channelDidFail {
    [_pods note:[NSString stringWithFormat:@"the channel did not open, try %d", _openTries]];
    if (_address) [self openChannelAfter:self.pauseBeforeNextTry];
}

- (void)channelDidOpen {
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(openChannel)
                                               object:nil];
    BOOL isSimulated = !_address;
    if (isSimulated && !self.didJustStart) {
        _wantsPopup = YES;
        _connectTime = CFAbsoluteTimeGetCurrent();
        APPreloadImages(_pods.product);
    }
    _hellos = 0;
    [self greet];
}

- (void)greet {
    _hellos++;
    [_pods sayHello];
    [self performSelector:@selector(claim) withObject:nil afterDelay:.6];
    [self performSelector:@selector(checkAnswer) withObject:nil afterDelay:AnswerTime];
}

// Without an answer, we have no values and can show no controls. Then a new channel can help.
- (void)checkAnswer {
    if (!_pods.isOpen || !_address) return;
    if (_pods.hasAnswered) {
        _openTries = 0;
        return;
    }
    [_pods note:[NSString stringWithFormat:@"no answer to greeting %d", _hellos]];
    if (_hellos < MaximumHellos) {
        [self greet];
    } else {
        [_pods closeChannel];
    }
}

- (void)channelDidClose {
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(checkAnswer)
                                               object:nil];
    [self reconnectIfNecessary];
    [APPopup dismiss];
    _isPlayingHere = NO;
    if (!_address) return;
    // Bluetooth is still connected. Try to open the channel again.
    [self openChannelAfter:MAX(2, self.pauseBeforeNextTry)];
}

// ---- the popup ----

- (void)batteryDidChange {
    BOOL isKnown = [_pods battery:APLeft].isKnown || [_pods battery:APRight].isKnown ||
                   [_pods battery:APHeadphones].isKnown;
    if (!_wantsPopup || !isKnown) return;
    // The name and the modes come at the same time as the batteries. Wait for them.
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(showPopup)
                                               object:nil];
    [self performSelector:@selector(showPopup) withObject:nil afterDelay:.12];
}

- (void)showPopup {
    if (!_wantsPopup) return;
    _wantsPopup = NO;
    if (!APPreference(@"popup", YES)) return;
    // Nobody can see the popup while the screen is off. So it waits for the screen.
    SBAwayController *lockScreen = [SB(SBAwayController) sharedAwayController];
    _waitsForScreen = lockScreen.isLocked && lockScreen.isDimmed;
    NSLog(@"airpods: popup%@", _waitsForScreen ? @" waits for the screen" : @"");
    if (!_waitsForScreen) [APPopup showPods:_pods];
}

// The app and the page in Settings have a button for this.
- (void)observeRequests {
    int token;
    notify_register_dispatch(APConnect, &token, dispatch_get_main_queue(), ^(int t) {
        _reconnects = 0; // the user decides
        [self connectAddress:[APModel lastUsedAddress:NULL]];
    });
    notify_register_dispatch(APDisconnect, &token, dispatch_get_main_queue(),
                             ^(int t) { [[self connectedAirPods] disconnect]; });
}

- (void)observeScreen {
    int token;
    notify_register_dispatch("com.apple.iokit.hid.displayStatus", &token, dispatch_get_main_queue(),
                             ^(int token) {
                                 uint64_t isOn = 0;
                                 notify_get_state(token, &isOn);
                                 if (isOn) [self screenDidTurnOn];
                             });
}

- (void)screenDidTurnOn {
    if (!_waitsForScreen) return;
    _waitsForScreen = NO;
    if (CFAbsoluteTimeGetCurrent() - _connectTime > MaximumScreenWait) return; // too late
    // The lock screen appears first.
    After(.4, ^{
        if (_address || _pods.isOpen) [APPopup showPods:_pods];
    });
}

// ---- stay connected ----
//
// AirPods keep a connection to two devices. If a third device of the owner comes (a watch, a Mac),
// they disconnect one that does not say that it uses them. Newer versions of iOS say this when they
// start to play. iOS 6 does not know about it, so do it here.

- (SBMediaController *)player {
    return [SB(SBMediaController) sharedInstance];
}

- (void)claim {
    BOOL isFree = _pods.source != APSourceOtherDevice;
    if (_pods.isOpen && (isFree || self.player.isPlaying)) [_pods setSetting:APSettingOwner to:1];
}

- (void)playbackDidChange {
    if (_isGivingWay) return;
    if (self.player.isPlaying) {
        [self claim];
        // The user needs the controls now, do not wait for the next slow try.
        if (_address && !_pods.isOpen && _openTries >= QuickOpenTries) [self openChannelAfter:0];
    } else {
        _pauseTime = CFAbsoluteTimeGetCurrent();
    }
}

- (void)otherDevicesDidChange {
    if (self.player.isPlaying && !_isGivingWay) [self claim];
}

// If the owner continues on a different device, stop the music here and release the AirPods.
- (void)sourceDidChange {
    if (_pods.source == APSourceThisPhone) {
        _isPlayingHere = YES;
        return;
    }
    if (_pods.source == APSourceNone) return;
    if (_isPlayingHere && self.player.isPlaying) {
        _isGivingWay = YES;
        [self.player pause];
        [_pods setSetting:APSettingOwner to:0];
        After(1.5, ^{ _isGivingWay = NO; });
    }
    _isPlayingHere = NO;
}

// ---- connect again ----

- (void)reconnectIfNecessary {
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    // iOS pauses the music when the headphones disappear, possibly before we get this event.
    BOOL wasPlaying = self.player.isPlaying || now - _pauseTime < 1;
    BOOL lostPlace = _pods.closeReason == APCloseReasonNoRoom && wasPlaying;
    BOOL lostMainBud = _pods.closeReason == APCloseReasonPowerOff && _pods.budsOutOfCase > 0;
    NSString *address = _address ?: _pods.address;
    if (!address || !(lostPlace || lostMainBud)) return;

    // Do not fight with another device that always comes back. Both would lose the sound again and
    // again, and nobody could use the AirPods.
    if (now - _reconnectTime > (lostPlace ? ReconnectPause : BudPause)) _reconnects = 0;
    if (_reconnects >= MaximumReconnects) {
        [_pods note:@"another device always takes the AirPods, stop"];
        return;
    }
    _reconnects++;
    _reconnectTime = now;
    _resumesMusic = wasPlaying;
    [_pods note:[NSString stringWithFormat:@"disconnected (%d), connect again, try %d",
                                           _pods.closeReason, _reconnects]];
    After(1.2, ^{
        [self connectAddress:address];
        _resumeChecks = 0;
        [self resumeMusic];
    });
}

- (void)connectAddress:(NSString *)address {
    BluetoothManager *manager = [SB(BluetoothManager) sharedInstance];
    if ([[manager.connectedDevices valueForKey:@"address"] containsObject:address]) return;
    for (BluetoothDevice *device in manager.pairedDevices) {
        if ([device.address isEqual:address]) [manager connectDevice:device];
    }
}

// Continue the song, but only when the sound goes to the AirPods. It must not come out of the
// loudspeaker of the phone.
- (void)resumeMusic {
    if (!_resumesMusic) return;
    BluetoothDevice *device = [self connectedAirPods];
    BOOL isReady = _pods.isOpen && (device.connectedServices & BluetoothServiceMusic);
    if (isReady) {
        _resumesMusic = NO;
        After(.7, ^{
            if (_pods.isOpen && !self.player.isPlaying) [self.player play];
        });
    } else if (++_resumeChecks < 40) {
        After(.4, ^{ [self resumeMusic]; });
    } else {
        _resumesMusic = NO;
    }
}

@end
