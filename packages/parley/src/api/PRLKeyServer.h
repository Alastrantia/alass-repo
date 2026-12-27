// A small web page for the Wi-Fi at home: the user types the API key on a computer, not on the
// small keyboard of the phone. The page is res/computer.html.
//
// The Wi-Fi can have other users, and the page has no HTTPS. So the page encrypts the key with a
// code that is only on the screen of the phone. The server accepts one key, then it stops.
#import <Foundation/Foundation.h>

@interface PRLKeyServer : NSObject

@property (nonatomic, readonly)
    NSString *address;                          // "http://192.168.1.5:8080", or nil without Wi-Fi
@property (nonatomic, readonly) NSString *code; // "K7QF-3MXP-T2WD"
@property (nonatomic, copy) void (^onKey)(NSString *key); // on the main thread

- (BOOL)start;
- (void)stop;

@end
