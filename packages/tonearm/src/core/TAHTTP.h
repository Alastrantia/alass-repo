// A small HTTP/1.1 client. See TAHTTP.m for the reason.
#import <Foundation/Foundation.h>

@interface TAHTTP : NSObject
// Blocks until the answer is there. Never call it on the main thread.
+ (NSData *)sync:(NSURLRequest *)request
        response:(NSHTTPURLResponse **)response
           error:(NSError **)error;
// `done` runs on a background queue.
+ (TAHTTP *)send:(NSURLRequest *)request
            done:(void (^)(NSData *data, NSHTTPURLResponse *response, NSError *error))done;
- (void)cancel;
@end
