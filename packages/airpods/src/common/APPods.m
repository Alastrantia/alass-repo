#import "APPods.h"
#import "APHubClient.h"
#import "APModel.h"
#import "APResources.h"
#import "../hub/hub_protocol.h"

NSString *const APPodsDidOpen = @"APPodsDidOpen";
NSString *const APPodsDidClose = @"APPodsDidClose";
NSString *const APPodsDidFail = @"APPodsDidFail";
NSString *const APPodsDidChange = @"APPodsDidChange";
NSString *const APPodsBatteryDidChange = @"APPodsBatteryDidChange";
NSString *const APPodsModeDidChange = @"APPodsModeDidChange";
NSString *const APPodsEarsDidChange = @"APPodsEarsDidChange";
NSString *const APPodsSpeechDidChange = @"APPodsSpeechDidChange";
NSString *const APPodsSourceDidChange = @"APPodsSourceDidChange";
NSString *const APPodsDevicesDidChange = @"APPodsDevicesDidChange";

// Packets start with 04 00 04 00, then the operation (2 bytes), then the data.
// The LibrePods project found out what the operations mean.
enum { PacketMark = 0x04, PacketHeaderSize = 6 };
typedef enum {
    OperationBattery = 0x04,
    OperationEars = 0x06,
    OperationSetting = 0x09,
    OperationSource = 0x0E,
    OperationRename = 0x1A,
    OperationInformation = 0x1D,
    OperationDevices = 0x2E,
    OperationSpeech = 0x4B,
} Operation;

// These packets must be the same as in LibrePods, byte for byte. tests/unit/test_airpods.py
// compares them. If a byte is missing, the AirPods do not answer.
static const uint8_t Hello[] = {0, 0, 4, 0, 1, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0};
static const uint8_t Features[] = {4, 0, 4, 0, 0x4D, 0, 0xD7, 0, 0, 0, 0, 0, 0, 0};
static const uint8_t SendAllValues[] = {4, 0, 4, 0, 0x0F, 0, 0xFF, 0xFF, 0xFF, 0xFF};

static const int ToneSecondValue = 0x50; // the AirPods report the same number

static NSString *AddressFromBytes(const uint8_t *b) {
    return [NSString
        stringWithFormat:@"%02X:%02X:%02X:%02X:%02X:%02X", b[0], b[1], b[2], b[3], b[4], b[5]];
}

NSString *APModeKey(APMode mode) {
    switch (mode) {
    case APModeCancellation:
        return @"anc";
    case APModeTransparency:
        return @"trans";
    case APModeAdaptive:
        return @"adapt";
    default:
        return @"off";
    }
}

NSString *APModeName(APMode mode) {
    switch (mode) {
    case APModeCancellation:
        return APText(@"Noise Cancellation");
    case APModeTransparency:
        return APText(@"Transparency");
    case APModeAdaptive:
        return APText(@"Adaptive");
    default:
        return APText(@"Off");
    }
}

@interface APPods () <APHubClientDelegate>
@end

@implementation APPods {
    APHubClient *_hub;
    APBattery _batteries[APBatteryCount];
    int _values[256],
        _secondValues[256]; // the number of the setting is the index; -1: not reported
    BOOL _wasRenamed;       // the information packet can contain the old name
    BOOL _willPostChange;
    BOOL _isOldConnection; // see hubDidConnect

    // See "the noise mode" below.
    APMode _wantedMode, _sentMode, _reportedMode; // 0: none
}

+ (APPods *)shared {
    static APPods *shared;
    if (!shared) shared = [self new];
    return shared;
}

- (id)init {
    if ((self = [super init])) {
        _hub = [APHubClient new];
        _hub.delegate = self;
        [self forget];
    }
    return self;
}

- (void)start {
    [_hub start];
}

- (void)stop {
    [_hub stop];
}

- (void)useLastUsed {
    if (_isOpen) return;
    NSString *name = nil;
    NSString *address = [APModel lastUsedAddress:&name];
    if (!address) return;
    self.address = address;
    self.product = [APModel productOfAddress:address];
    self.name = name;
}

- (void)forget {
    _isOpen = _hasAnswered = NO;
    _budsInEar = -1;
    _speechLevel = 0;
    _source = APSourceNone;
    _wantedMode = _sentMode = _reportedMode = 0;
    _modelNumber = _serialNumber = _firmware = nil;
    _wasRenamed = NO;
    memset(_batteries, 0, sizeof _batteries);
    for (int i = 0; i < 256; i++)
        _values[i] = _secondValues[i] = -1;
}

- (void)post:(NSString *)notification {
    [[NSNotificationCenter defaultCenter] postNotificationName:notification object:self];
}

// The AirPods send about 35 packets when they connect. Wait a short time, so that the screen
// changes one time and not 35 times.
- (void)postChange {
    if (_willPostChange) return;
    _willPostChange = YES;
    dispatch_after(dispatch_time(0, .06 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        _willPostChange = NO;
        [self post:APPodsDidChange];
    });
}

// ---- the channel ----

- (void)openChannel {
    unsigned parts[6];
    int count = sscanf(_address.UTF8String ?: "", "%x:%x:%x:%x:%x:%x", &parts[0], &parts[1],
                       &parts[2], &parts[3], &parts[4], &parts[5]);
    if (count != 6) return;
    uint8_t bytes[6];
    for (int i = 0; i < 6; i++)
        bytes[i] = parts[i];
    [_hub sendMessage:HubConnect bytes:bytes length:6];
}

- (void)closeChannel {
    [_hub sendMessage:HubClose bytes:"" length:0];
}

- (void)note:(NSString *)text {
    NSLog(@"airpods: %@", text);
    NSData *bytes = [text dataUsingEncoding:NSUTF8StringEncoding];
    [_hub sendMessage:HubNote bytes:bytes.bytes length:(int)bytes.length];
}

- (void)sayHello {
    [_hub sendMessage:HubSend bytes:Hello length:sizeof Hello];
    // They need a moment before they accept other packets.
    dispatch_after(dispatch_time(0, .3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [_hub sendMessage:HubSend bytes:Features length:sizeof Features];
        [_hub sendMessage:HubSend bytes:SendAllValues length:sizeof SendAllValues];
    });
}

// The hub sends the values immediately after the connection, but only if the channel is open. After
// `stop` and `start`, we can still have the values of a channel that is closed now.
- (void)hubDidConnect {
    if (!_isOpen) return;
    _isOldConnection = YES;
    dispatch_after(dispatch_time(0, .3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (_isOldConnection) [self hubDidDisappear];
        _isOldConnection = NO;
    });
}

- (void)hubDidDisappear {
    BOOL wasOpen = _isOpen;
    _closeReason = 0; // the old reason is from a different channel
    [self forget];
    if (wasOpen) [self post:APPodsDidClose];
    [self postChange];
}

- (void)hubDidSendMessage:(uint8_t)type data:(NSData *)data {
    const uint8_t *bytes = data.bytes;
    int length = (int)data.length;
    switch (type) {
    case HubOpened:
        _isOldConnection = NO;
        _isOpen = YES;
        _budsOutOfCase = 0;
        if (length >= 6) [self useAddress:AddressFromBytes(bytes)];
        [self post:APPodsDidOpen];
        break;
    case HubFailed:
        [self forget];
        [self post:APPodsDidFail];
        break;
    case HubClosed:
        _closeReason = length >= 2 ? bytes[0] | bytes[1] << 8 : 0;
        [self forget];
        [self post:APPodsDidClose];
        break;
    case HubPacket:
        if (length >= PacketHeaderSize && bytes[0] == PacketMark)
            [self readPacket:bytes length:length];
        break;
    }
    [self postChange];
}

- (void)useAddress:(NSString *)address {
    if (_address && ![address caseInsensitiveCompare:_address]) return;
    self.address = address;
    self.product = [APModel productOfAddress:address];
    self.name = [APModel modelWithProduct:_product].name; // until they tell the real name
}

// ---- packets from the AirPods ----

- (void)readPacket:(const uint8_t *)packet length:(int)packetLength {
    const uint8_t *data = packet + PacketHeaderSize;
    int length = packetLength - PacketHeaderSize;
    switch ((Operation)(packet[4] | packet[5] << 8)) {
    case OperationBattery:
        [self readBatteries:data length:length];
        break;
    case OperationEars:
        if (length >= 2) [self readEars:data];
        break;
    case OperationSetting:
        if (length >= 3) [self readSetting:data[0] value:data[1] second:data[2]];
        break;
    case OperationSource:
        if (length >= 7) [self readSource:data];
        break;
    case OperationRename:
        [self readName:data length:length];
        break;
    case OperationInformation:
        [self readInformation:data length:length];
        break;
    case OperationDevices:
        [self post:APPodsDevicesDidChange];
        break;
    case OperationSpeech:
        if (length >= 4) {
            _speechLevel = data[3];
            [self post:APPodsSpeechDidChange];
        }
        break;
    }
}

// Data: the count, then 5 bytes for each battery: part, 1, level, state, 1.
- (void)readBatteries:(const uint8_t *)data length:(int)length {
    enum { EntrySize = 5 };
    enum { PartHeadphones = 1, PartRight = 2, PartLeft = 4, PartCase = 8 };
    enum { StateCharging = 1, StateNotConnected = 4, StateOptimizedCharging = 5 };
    if (length < 1) return;
    _hasAnswered = YES;
    for (int i = 0; i < data[0]; i++) {
        const uint8_t *entry = data + 1 + i * EntrySize;
        if (entry + EntrySize - 1 > data + length) break; // the last byte can be missing
        APBattery *battery;
        switch (entry[0]) {
        case PartHeadphones:
            battery = &_batteries[APHeadphones];
            break;
        case PartRight:
            battery = &_batteries[APRight];
            break;
        case PartLeft:
            battery = &_batteries[APLeft];
            break;
        case PartCase:
            battery = &_batteries[APCase];
            break;
        default:
            continue;
        }
        int level = entry[2], state = entry[3];
        battery->isConnected = state != 0 && state != StateNotConnected;
        battery->isCharging = state == StateCharging || state == StateOptimizedCharging;
        if (battery->isConnected && level <= 100) {
            battery->isKnown = YES;
            battery->level = level;
        }
    }
    [self post:APPodsBatteryDidChange];
}

// Data: one byte for each bud. 0: in the ear, 1: out of the ear, 2: in the case.
- (void)readEars:(const uint8_t *)data {
    enum { InEar = 0, InCase = 2 };
    _budsOutOfCase = (data[0] < InCase) + (data[1] < InCase);
    int budsInEar = (data[0] == InEar) + (data[1] == InEar);
    if (budsInEar == _budsInEar) return;
    _budsInEar = budsInEar;
    [self post:APPodsEarsDidChange];
}

- (void)readSetting:(APSetting)setting value:(int)value second:(int)second {
    if (setting == APSettingMode) {
        [self readMode:value];
        return;
    }
    _values[setting] = value;
    _secondValues[setting] = second;
}

// Data: the address of the device in reverse order (6 bytes), then 0: nothing, 1: a call, 2: music.
- (void)readSource:(const uint8_t *)data {
    APSource source = APSourceNone;
    if (data[6]) {
        uint8_t address[6];
        for (int i = 0; i < 6; i++)
            address[i] = data[5 - i];
        BOOL isThisPhone = ![AddressFromBytes(address) caseInsensitiveCompare:APPhoneAddress()];
        source = isThisPhone ? APSourceThisPhone : APSourceOtherDevice;
    }
    if (source == _source) return;
    _source = source;
    [self post:APPodsSourceDidChange];
}

// Another client of the hub changed the name. Data: 1, the length, 0, the name.
- (void)readName:(const uint8_t *)data length:(int)length {
    if (length < 3 || 3 + data[1] > length) return;
    self.name = [[NSString alloc] initWithBytes:data + 3
                                         length:data[1]
                                       encoding:NSUTF8StringEncoding];
    _wasRenamed = YES;
}

// Data: 5 bytes, then texts that end with a zero: name, model number, maker, serial number,
// firmware.
- (void)readInformation:(const uint8_t *)data length:(int)length {
    enum { TextsStart = 5, Name = 0, ModelNumber = 1, SerialNumber = 3, Firmware = 4 };
    NSMutableArray *texts = [NSMutableArray array];
    for (int start = TextsStart; start < length && texts.count <= Firmware;) {
        int end = start;
        while (end < length && data[end])
            end++;
        NSString *text = [[NSString alloc] initWithBytes:data + start
                                                  length:end - start
                                                encoding:NSUTF8StringEncoding];
        [texts addObject:text ?: @""];
        start = end + 1;
    }
    if (texts.count <= Firmware) return;
    if (!_wasRenamed) self.name = texts[Name];
    _modelNumber = texts[ModelNumber];
    _serialNumber = texts[SerialNumber];
    _firmware = texts[Firmware];
}

// ---- values ----

- (APBattery)battery:(APBatteryPart)part {
    return _batteries[part];
}

- (int)lowestLevel {
    if (_batteries[APHeadphones].isKnown) return _batteries[APHeadphones].level;
    int lowest = -1;
    for (APBatteryPart part = APLeft; part <= APRight; part++) {
        APBattery battery = _batteries[part];
        if (!battery.isKnown || !battery.isConnected) continue;
        if (lowest < 0 || battery.level < lowest) lowest = battery.level;
    }
    return lowest;
}

- (BOOL)hasSetting:(APSetting)setting {
    return _values[setting] >= 0;
}

- (int)valueOfSetting:(APSetting)setting {
    return _values[setting];
}

- (int)secondValueOfSetting:(APSetting)setting {
    return _secondValues[setting];
}

- (APMode)mode {
    return _values[APSettingMode];
}

- (NSArray *)modes {
    if (![self hasSetting:APSettingMode]) return @[];
    // Only AirPods with the Adaptive mode report one of these settings.
    BOOL hasAdaptive =
        [self hasSetting:APSettingAdaptiveLevel] || [self hasSetting:APSettingConversation];
    BOOL hasOff = ![self hasSetting:APSettingAllowOff] || _values[APSettingAllowOff] == 1 ||
                  self.mode == APModeOff;
    NSMutableArray *modes = [NSMutableArray array];
    if (hasOff) [modes addObject:@(APModeOff)];
    [modes addObject:@(APModeTransparency)];
    if (hasAdaptive) [modes addObject:@(APModeAdaptive)];
    [modes addObject:@(APModeCancellation)];
    return modes;
}

// ---- changes ----

- (void)setSetting:(APSetting)setting to:(int)value {
    if (setting == APSettingMode) {
        [self changeModeTo:value];
    } else {
        BOOL isTone = setting == APSettingToneVolume;
        [self setSetting:setting to:value second:isTone ? ToneSecondValue : 0];
    }
}

- (void)setSetting:(APSetting)setting to:(int)value second:(int)second {
    _values[setting] = value;
    _secondValues[setting] = second;
    uint8_t packet[11] = {PacketMark, 0, 4, 0, OperationSetting, 0, setting, value, second};
    [_hub sendMessage:HubSend bytes:packet length:sizeof packet];
    [self postChange];
}

- (void)rename:(NSString *)name {
    enum { MaximumLength = 100 };
    NSData *text = [name dataUsingEncoding:NSUTF8StringEncoding];
    if (!text.length || text.length > MaximumLength) return;
    uint8_t packet[PacketHeaderSize + 3 + MaximumLength] = {PacketMark,      0, 4, 0,
                                                            OperationRename, 0, 1, text.length};
    memcpy(packet + PacketHeaderSize + 3, text.bytes, text.length);
    [_hub sendMessage:HubSend bytes:packet length:PacketHeaderSize + 3 + (int)text.length];
    self.name = name;
    _wasRenamed = YES;
    [self postChange];
}

// ---- the noise mode ----
//
// The AirPods need one or two seconds to change the mode. During this time they can still report an
// older mode. If the user taps quickly, the selection must not jump back. Thus:
// - show the mode that the user selected immediately,
// - send only one change at a time, and ignore reports of other modes until the AirPods confirm it,
// - then send only the last selection.

- (void)changeModeTo:(APMode)mode {
    _values[APSettingMode] = _wantedMode = mode;
    if (!_sentMode) [self sendWantedMode];
    [self post:APPodsDidChange]; // now, so that the control reacts to the finger immediately
}

- (void)sendWantedMode {
    _sentMode = _wantedMode;
    [self setSetting:APSettingMode to:_sentMode second:0];
    [self performSelector:@selector(modeWasNotConfirmed) withObject:nil afterDelay:3];
}

- (void)readMode:(APMode)mode {
    _reportedMode = mode;
    if (_sentMode) {
        if (mode != _sentMode) return;
        [self finishModeChange];
        return;
    }
    APMode oldMode = self.mode;
    _values[APSettingMode] = mode;
    BOOL isFirstReport = (int)oldMode < 0;
    if (!isFirstReport && mode != oldMode) [self post:APPodsModeDidChange];
}

- (void)finishModeChange {
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(modeWasNotConfirmed)
                                               object:nil];
    BOOL hasNewSelection = _wantedMode != _sentMode;
    _sentMode = 0;
    if (hasNewSelection) {
        [self sendWantedMode];
    } else {
        _wantedMode = 0;
    }
}

// The AirPods can refuse a mode, for example with only one bud in an ear. Then show the real mode.
- (void)modeWasNotConfirmed {
    if (!_sentMode) return;
    [self finishModeChange];
    if (_sentMode || !_reportedMode) return;
    _values[APSettingMode] = _reportedMode;
    [self postChange];
}

@end
