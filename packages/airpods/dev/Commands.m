// The commands of the AirPods app for the tests (see shared/dev/TestServer.h). Only in the test
// builds.
#import "APPods.h"
#import "dev/MacScreen.h"
#import "dev/TestServer.h"
#import "dev/ViewTree.h"

@interface APTestCommands : NSObject
@end

@interface APPods (Hub)
- (void)hubDidSendMessage:(uint8_t)type data:(NSData *)data;
@end

static UINavigationController *Navigation(void) {
#if TARGET_OS_MACCATALYST
    return (UINavigationController *)MacScreenRoot();
#else
    return (UINavigationController *)[UIApplication sharedApplication].keyWindow.rootViewController;
#endif
}

static NSData *BytesFromHex(NSString *hex) {
    NSMutableData *data = [NSMutableData data];
    for (NSUInteger i = 0; i + 1 < hex.length; i += 2) {
        uint8_t byte = strtoul([hex substringWithRange:NSMakeRange(i, 2)].UTF8String, NULL, 16);
        [data appendBytes:&byte length:1];
    }
    return data;
}

@implementation APTestCommands

+ (void)load {
    [[NSOperationQueue mainQueue] addOperationWithBlock:^{ [self addCommands]; }];
}

+ (void)on:(NSString *)name do:(void (^)(NSString *argument))block {
    [TestServer addCommand:name
                     block:^id(NSString *argument) {
                         block(argument);
                         return @"ok";
                     }];
}

+ (void)addCommands {
    [self on:@"open" // the visible row with this title
          do:^(NSString *argument) {
              UITableViewCell *cell = FindView(^BOOL(UIView *view) {
                  return [view isKindOfClass:[UITableViewCell class]] &&
                         [[(UITableViewCell *)view textLabel].text isEqual:argument];
              });
              UITableView *table = (UITableView *)Navigation().topViewController.view;
              [table.delegate tableView:table
                  didSelectRowAtIndexPath:[table indexPathForCell:cell]];
          }];
    [TestServer addCommand:@"page"
                     block:^id(NSString *argument) {
                         return @{@"title" : Navigation().topViewController.title ?: @""};
                     }];
    [self on:@"back"
          do:^(NSString *argument) { [Navigation() popToRootViewControllerAnimated:NO]; }];
    [self on:@"pods" // "product name": what Bluetooth reports
          do:^(NSString *argument) {
              NSRange space = [argument rangeOfString:@" "];
              [APPods shared].product = [argument substringToIndex:space.location].intValue;
              [APPods shared].name = [argument substringFromIndex:space.location + 1];
          }];
    [self on:@"hub" // "type hex": a message of the hub
          do:^(NSString *argument) {
              NSData *data = BytesFromHex([argument substringFromIndex:MIN(2, argument.length)]);
              [[APPods shared] hubDidSendMessage:[argument characterAtIndex:0] data:data];
          }];
}

@end
