// The connection of SpringBoard or Settings to the hub in BTServer.
#import <Foundation/Foundation.h>

@protocol APHubClientDelegate
- (void)hubDidSendMessage:(uint8_t)type data:(NSData *)data;
- (void)hubDidDisappear; // BTServer stopped. The client connects again when BTServer is back.
@end

@interface APHubClient : NSObject
@property (nonatomic, weak) id<APHubClientDelegate> delegate;
- (void)start; // connect, and try again until it works
- (void)sendMessage:(uint8_t)type bytes:(const void *)bytes length:(int)length;
@end
