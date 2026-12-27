// One request with shared/net/HTTPSRequest, without the internet:
//
//     https ROOT.cer PORT HOST PATH... [cancel]
//
// It gets one path after the other and prints a line of JSON for the last one: {status, headers,
// body, parts, error}. With "cancel" it cancels the request after the first part.
#import "HTTPSRequest.h"
#import "TLS.h"

BOOL TestNetworkOffline;
int TestNetworkServer;

static NSDictionary *Send(NSString *host, int port, NSString *path, BOOL cancels) {
    NSMutableDictionary *result = [@{@"error" : @0} mutableCopy];
    NSMutableData *body = [NSMutableData data];
    __block int parts = 0;
    dispatch_semaphore_t end = dispatch_semaphore_create(0);
    HTTPSRequest *request = [HTTPSRequest new];
    request.host = host;
    request.port = port;
    request.path = path;
    request.timeout = 1;
    request.onResponse = ^(NSInteger status, NSDictionary *headers) {
        result[@"status"] = @(status);
        result[@"headers"] = headers;
    };
    __weak HTTPSRequest *weakRequest = request;
    request.onData = ^(NSData *data) {
        parts++;
        [body appendData:data];
        if (!cancels) return;
        [weakRequest cancel];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 2),
                       dispatch_get_main_queue(), ^{ dispatch_semaphore_signal(end); });
    };
    request.onEnd = ^(NSError *error) {
        result[@"ended"] = @YES;
        result[@"error"] = @(error.code);
        dispatch_semaphore_signal(end);
    };
    [request start];
    while (dispatch_semaphore_wait(end, DISPATCH_TIME_NOW))
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    result[@"body"] = [[NSString alloc] initWithData:body encoding:NSISOLatin1StringEncoding];
    result[@"parts"] = @(parts);
    return result;
}

int main(int count, char **arguments) {
    @autoreleasepool {
        NSData *root = [NSData dataWithContentsOfFile:@(arguments[1])];
        TLSAddRoot(root.bytes, root.length);
        NSDictionary *result = nil;
        for (int i = 4; i < count && strcmp(arguments[i], "cancel"); i++)
            result = Send(@(arguments[3]), atoi(arguments[2]), @(arguments[i]),
                          !strcmp(arguments[count - 1], "cancel"));
        NSData *json = [NSJSONSerialization dataWithJSONObject:result options:0 error:NULL];
        printf("%.*s\n", (int)json.length, (const char *)json.bytes);
    }
}
