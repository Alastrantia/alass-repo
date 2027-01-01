// The connected AirPods: battery levels, settings and events.
//
// SpringBoard and Settings each have one object of this class. Both get the same packets from the
// hub. All methods are for the main thread.
#import <Foundation/Foundation.h>

typedef enum { APLeft, APRight, APCase, APHeadphones, APBatteryCount } APBatteryPart;

typedef struct {
    BOOL isKnown;     // the AirPods reported a level at least one time
    BOOL isConnected; // it reports now (a closed case does not)
    BOOL isCharging;
    int level; // percent
} APBattery;

typedef enum {
    APModeOff = 1,
    APModeCancellation = 2,
    APModeTransparency = 3,
    APModeAdaptive = 4,
} APMode;

// The settings in the AirPods, with their numbers in the protocol.
// For a switch, 1 is on and 2 is off.
typedef enum {
    APSettingMicrophone = 0x01,
    APSettingOwner = 0x06, // 1: this phone uses the AirPods
    APSettingMode = 0x0D,
    APSettingHoldAction = 0x16,
    APSettingPressSpeed = 0x17,
    APSettingHoldTime = 0x18,
    APSettingModeCycle = 0x1A, // a bit for each mode
    APSettingOneBudCancellation = 0x1B,
    APSettingToneVolume = 0x1F,
    APSettingVolumeSwipe = 0x25,
    APSettingPersonalVolume = 0x26,
    APSettingConversation = 0x28,
    APSettingAdaptiveLevel = 0x2E,
    APSettingCaseSounds = 0x31,
    APSettingAllowOff = 0x34,
    APSettingSleepPause = 0x35,
} APSetting;

// Why the AirPods closed the channel. The stack adds 700 to the error number of Bluetooth.
enum {
    APCloseReasonNoRoom = 720,   // another device took the place of this phone
    APCloseReasonPowerOff = 721, // they sleep, or the other bud became the main bud
};

typedef enum { APSourceNone, APSourceThisPhone, APSourceOtherDevice } APSource;

// Notifications. The object is the APPods.
extern NSString *const APPodsDidOpen;
extern NSString *const APPodsDidClose;
extern NSString *const APPodsDidFail;   // the channel did not open
extern NSString *const APPodsDidChange; // a value changed; comes once for a group of packets
extern NSString *const APPodsBatteryDidChange;
extern NSString *const APPodsModeDidChange; // the user changed the mode on the AirPods
extern NSString *const APPodsEarsDidChange;
extern NSString *const APPodsSpeechDidChange;
extern NSString *const APPodsSourceDidChange;
extern NSString *const APPodsDevicesDidChange; // another device connected or disconnected

@interface APPods : NSObject

+ (APPods *)shared;
- (void)start; // connect to the hub
- (void)stop;  // disconnect, and keep the values. After `start`, the hub sends all values again.

// Bluetooth tells us these values before the channel is open.
@property (nonatomic, copy) NSString *name, *address;
@property (nonatomic) int product;

- (void)useLastUsed; // if no AirPods are connected: the values of the ones that were connected last

// The channel
@property (nonatomic, readonly) BOOL isOpen;
@property (nonatomic, readonly) int closeReason;
- (void)openChannel;
- (void)closeChannel;
- (void)note:(NSString *)text; // write a line to the log file of the hub
- (void)sayHello; // do this when the channel is open; then the AirPods send their values

// Did the AirPods send values since the channel opened? If they are busy, they ignore `sayHello`.
@property (nonatomic, readonly) BOOL hasAnswered;

// Values
@property (nonatomic, readonly) NSString *modelNumber, *serialNumber, *firmware;
@property (nonatomic, readonly) int budsInEar; // -1 if not known
@property (nonatomic, readonly) int budsOutOfCase;
@property (nonatomic, readonly)
    int speechLevel; // conversation awareness: 1 is loud speech, 9 is none
@property (nonatomic, readonly) APSource source; // the device whose sound plays
- (APBattery)battery:(APBatteryPart)part;
- (int)lowestLevel; // the bud that will be empty first, or -1

// Settings. AirPods report only the settings that they have.
- (BOOL)hasSetting:(APSetting)setting;
- (int)valueOfSetting:(APSetting)setting;
- (int)secondValueOfSetting:(APSetting)setting; // only APSettingHoldAction has one (left bud)
- (void)setSetting:(APSetting)setting to:(int)value;
- (void)setSetting:(APSetting)setting to:(int)value second:(int)second;
- (void)rename:(NSString *)name;

@property (nonatomic, readonly) APMode mode;
- (NSArray *)modes; // the modes that these AirPods offer, as numbers, from left to right

@end

NSString *APModeKey(APMode mode);  // the part of a picture name: off, trans, adapt, anc
NSString *APModeName(APMode mode); // for the user
