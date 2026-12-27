// One HTTPS request with a modern encryption. The answer arrives in parts, as the server sends it.
#import <Foundation/Foundation.h>

extern NSString *const HTTPSErrorDomain;

typedef enum {
    HTTPSErrorOffline = 1, // cannot reach the server
    HTTPSErrorInterrupted, // the connection broke before the end of the answer
    HTTPSErrorNotTrusted,  // the certificate is wrong. The date of the phone can be the reason.
    HTTPSErrorProtocol,    // the server speaks something else
} HTTPSError;

@interface HTTPSRequest : NSObject

@property (nonatomic, copy) NSString *method; // GET if there is no body, else POST
@property (nonatomic, copy) NSString *host, *path;
@property (nonatomic) int port; // default 443
@property (nonatomic, copy) NSDictionary *headers;
@property (nonatomic, copy) NSData *body;
@property (nonatomic) NSTimeInterval timeout; // the longest silence of the server, default 60 s

// These blocks run on the thread of the request, not on the main thread.
@property (nonatomic, copy) void (^onResponse)(NSInteger status, NSDictionary *headers)
    ; // names in small letters
@property (nonatomic, copy) void (^onData)(NSData *data);
@property (nonatomic, copy) void (^onEnd)(NSError *error); // always the last one, unless cancelled

- (void)start;
- (void)cancel; // no block runs after this, except one that runs now

@end
