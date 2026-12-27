// The parts of SpringBoard and BluetoothManager that this tweak uses. They have no public headers.
#import <UIKit/UIKit.h>

@interface BluetoothDevice : NSObject
- (void)disconnect;
- (NSString *)name;
- (NSString *)address;
- (unsigned)connectedServices;
@end
enum { BluetoothServiceMusic = 0x10 }; // a bit in connectedServices

@interface BluetoothManager : NSObject
+ (BluetoothManager *)sharedInstance;
- (NSArray *)connectedDevices;
- (NSArray *)pairedDevices;
- (void)connectDevice:(BluetoothDevice *)device;
@end

@interface SBMediaController : NSObject
+ (SBMediaController *)sharedInstance;
- (BOOL)isPlaying;
- (BOOL)play;
- (BOOL)pause;
- (float)volume;
- (void)setVolume:(float)volume;
- (void)_nowPlayingAppIsPlayingDidChange;
@end

@interface SBHUDView : UIView
- (id)initWithHUDViewLevel:(int)level;
- (void)setTitle:(NSString *)title;
- (void)setImage:(UIImage *)image;
@end

@interface SBHUDController : NSObject
+ (SBHUDController *)sharedHUDController;
- (void)presentHUDView:(UIView *)view autoDismissWithDelay:(double)delay;
@end

@interface SBStatusBarDataManager : NSObject
+ (SBStatusBarDataManager *)sharedDataManager;
- (void)_bluetoothBatteryChange;
@end

@interface SBAwayController : NSObject // the lock screen
+ (SBAwayController *)sharedAwayController;
- (BOOL)isLocked;
- (BOOL)isDimmed;
@end

@interface SBApplication : NSObject
- (NSString *)displayIdentifier;
@end

@interface SpringBoard : UIApplication // the class of the application object
- (SBApplication *)_accessibilityFrontMostApplication;
@end

// Tweaks cannot link to SpringBoard, so they must look for its classes at run time.
#define SB(name) ((Class)NSClassFromString(@ #name))
