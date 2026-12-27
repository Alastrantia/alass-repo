#import "TestNetwork.h"
#import "TestServer.h"

BOOL TestNetworkOffline;
int TestNetworkServer;

@interface TestNetwork : NSObject
@end
@implementation TestNetwork
+ (void)load {
    // On the Mac an environment variable has the port. On a phone the settings of the app have it.
    const char *port = getenv("LINEN_SERVER");
    @autoreleasepool {
        TestNetworkServer =
            port ? atoi(port)
                 : (int)[[NSUserDefaults standardUserDefaults] integerForKey:@"LINEN_SERVER"];
    }
    [TestServer addCommand:@"offline"
                     block:^id(NSString *argument) {
                         TestNetworkOffline = argument.boolValue;
                         return nil;
                     }];
    [TestServer addCommand:@"server"
                     block:^id(NSString *argument) {
                         TestNetworkServer = argument.intValue;
                         return nil;
                     }];
}
@end
