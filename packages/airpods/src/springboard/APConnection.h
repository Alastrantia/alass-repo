// Opens the control channel when AirPods connect, shows the popup, and keeps the connection.
#import <Foundation/Foundation.h>

@interface APConnection : NSObject
- (void)start;
- (void)playbackDidChange; // music started or stopped on this phone
- (void)screenDidTurnOn;
@end
