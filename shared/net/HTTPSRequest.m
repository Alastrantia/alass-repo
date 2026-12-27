#import "HTTPSRequest.h"
#include "TLS.h"
#include <fcntl.h>
#include <netdb.h>
#include <netinet/tcp.h>
#include <poll.h>
#include <sys/socket.h>
#ifdef ALASS_DEV
#import "dev/TestNetwork.h"
#endif

NSString *const HTTPSErrorDomain = @"HTTPSError";

static const double ConnectTimeout = 10, HandshakeTimeout = 20; // seconds
static const NSUInteger MaximumHeaderLength = 64 * 1024;

// ---- the socket ----

static BOOL ConnectWithTimeout(int socket, const struct addrinfo *address, double seconds) {
    int flags = fcntl(socket, F_GETFL);
    fcntl(socket, F_SETFL, flags | O_NONBLOCK);
    BOOL isConnected = connect(socket, address->ai_addr, address->ai_addrlen) == 0;
    if (!isConnected && errno == EINPROGRESS) {
        struct pollfd entry = {socket, POLLOUT, 0};
        int error = 0;
        socklen_t size = sizeof error;
        isConnected = poll(&entry, 1, seconds * 1000) == 1 &&
                      getsockopt(socket, SOL_SOCKET, SO_ERROR, &error, &size) == 0 && !error;
    }
    fcntl(socket, F_SETFL, flags);
    return isConnected;
}

// Tries each address of the host. Returns -1 if none answers.
static int Dial(const char *host, int port) {
    struct addrinfo hints = {.ai_socktype = SOCK_STREAM}, *addresses = NULL;
    char service[8];
    snprintf(service, sizeof service, "%d", port);
    if (getaddrinfo(host, service, &hints, &addresses)) return -1;
    int result = -1;
    for (struct addrinfo *address = addresses; address && result < 0; address = address->ai_next) {
        int candidate = socket(address->ai_family, SOCK_STREAM, IPPROTO_TCP);
        if (candidate < 0) continue;
        int on = 1;
        struct timeval sendTimeout = {30, 0};
        setsockopt(candidate, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on);
        setsockopt(candidate, IPPROTO_TCP, TCP_NODELAY, &on, sizeof on);
        setsockopt(candidate, SOL_SOCKET, SO_SNDTIMEO, &sendTimeout, sizeof sendTimeout);
        if (ConnectWithTimeout(candidate, address, address->ai_next ? 3 : ConnectTimeout)) {
            result = candidate;
        } else {
            close(candidate);
        }
    }
    freeaddrinfo(addresses);
    return result;
}

// iOS does not switch on the cellular radio for plain sockets. NSURLConnection does it.
static void WakeRadio(void) {
    NSURL *url = [NSURL URLWithString:@"http://captive.apple.com/hotspot-detect.html"];
    NSURLRequest *request = [NSURLRequest requestWithURL:url
                                             cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                         timeoutInterval:8];
    [NSURLConnection sendSynchronousRequest:request returningResponse:NULL error:NULL];
}

static void LoadRoots(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (NSString *path in [[NSBundle mainBundle] pathsForResourcesOfType:@"cer"
                                                                  inDirectory:nil]) {
            NSData *root = [NSData dataWithContentsOfFile:path];
            TLSAddRoot(root.bytes, root.length);
        }
    });
}

@implementation HTTPSRequest {
    int _socket;
    TLS *_tls; // NULL in the tests: their server on this computer has no encryption
    NSMutableData *_received;
    BOOL _isCancelled;
}

- (id)init {
    if ((self = [super init])) {
        _timeout = 60;
        _port = 443;
        _socket = -1;
    }
    return self;
}

- (void)start {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSError *error = nil;
        [self runWithError:&error];
        [self close];
        if (!self.isCancelled && self.onEnd) self.onEnd(error);
        // The blocks often refer to the owner of this object.
        self.onResponse = nil;
        self.onData = nil;
        self.onEnd = nil;
    });
}

- (void)cancel {
    @synchronized(self) {
        _isCancelled = YES;
        if (_socket >= 0) shutdown(_socket, SHUT_RDWR); // a waiting read returns immediately
    }
}

- (BOOL)isCancelled {
    @synchronized(self) {
        return _isCancelled;
    }
}

- (void)close {
    TLSFree(_tls);
    _tls = NULL;
    @synchronized(self) {
        if (_socket >= 0) close(_socket);
        _socket = -1;
    }
}

// ---- the steps of a request ----

static BOOL Fail(NSError **error, HTTPSError code) {
    *error = [NSError errorWithDomain:HTTPSErrorDomain code:code userInfo:nil];
    return NO;
}

- (BOOL)runWithError:(NSError **)error {
    if (![self connectWithError:error]) return NO;
    if (![self write:self.requestData]) return Fail(error, HTTPSErrorInterrupted);
    _received = [NSMutableData data];
    NSDictionary *headers = nil;
    NSInteger status = [self readHeaders:&headers];
    if (status < 0) return Fail(error, HTTPSErrorInterrupted);
    if (!status) return Fail(error, HTTPSErrorProtocol);
    if (!self.isCancelled && self.onResponse) self.onResponse(status, headers);
    BOOL isChunked = [[headers[@"transfer-encoding"] lowercaseString] isEqual:@"chunked"];
    BOOL isComplete =
        isChunked ? [self readChunks] : [self readBodyWithLength:headers[@"content-length"]];
    return isComplete || Fail(error, HTTPSErrorInterrupted);
}

- (BOOL)connectWithError:(NSError **)error {
    const char *host = _host.UTF8String;
    int port = _port;
    BOOL isPlain = NO;
#ifdef ALASS_DEV
    if (TestNetworkOffline) return Fail(error, HTTPSErrorOffline);
    if (TestNetworkServer) {
        host = "127.0.0.1";
        port = TestNetworkServer;
        isPlain = YES;
    }
#endif
    int socket = Dial(host, port);
    if (socket < 0 && !isPlain) {
        WakeRadio();
        socket = Dial(host, port);
    }
    if (socket < 0) return Fail(error, HTTPSErrorOffline);
    @synchronized(self) {
        _socket = socket;
    }
    if (self.isCancelled) return Fail(error, HTTPSErrorInterrupted);
    if (isPlain) return YES;
    LoadRoots();
    TLSResult result;
    _tls = TLSStart(socket, host, HandshakeTimeout, &result);
    if (_tls) return YES;
    return Fail(error, result == TLSNotTrusted     ? HTTPSErrorNotTrusted
                       : result == TLSNoConnection ? HTTPSErrorOffline
                                                   : HTTPSErrorProtocol);
}

- (NSData *)requestData {
    NSMutableString *head = [NSMutableString string];
    [head appendFormat:@"%@ %@ HTTP/1.1\r\n", _method ?: (_body ? @"POST" : @"GET"), _path];
    [head appendFormat:@"Host: %@\r\nConnection: close\r\n", _host];
    if (_body) [head appendFormat:@"Content-Length: %u\r\n", (unsigned)_body.length];
    for (NSString *name in _headers)
        [head appendFormat:@"%@: %@\r\n", name, _headers[name]];
    [head appendString:@"\r\n"];
    NSMutableData *data = [[head dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
    if (_body) [data appendData:_body];
    return data;
}

// ---- read the answer ----

// Reads more bytes into _received. NO at the end, for an error, or if the request is cancelled.
- (BOOL)readMore {
    char buffer[8192];
    ssize_t count = [self read:buffer capacity:sizeof buffer];
    if (count <= 0 || self.isCancelled) return NO;
    [_received appendBytes:buffer length:count];
    return YES;
}

// Takes the text up to the next occurrence of `end` out of _received. nil if it does not come.
- (NSString *)readTextUntil:(const char *)end {
    NSData *endData = [NSData dataWithBytes:end length:strlen(end)];
    for (;;) {
        NSRange range = [_received rangeOfData:endData
                                       options:0
                                         range:NSMakeRange(0, _received.length)];
        if (range.location != NSNotFound) {
            NSData *data = [_received subdataWithRange:NSMakeRange(0, range.location)];
            [_received replaceBytesInRange:NSMakeRange(0, NSMaxRange(range))
                                 withBytes:NULL
                                    length:0];
            return [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
        }
        if (_received.length > MaximumHeaderLength || ![self readMore]) return nil;
    }
}

// Returns the HTTP status, 0 if the answer is not HTTP, or -1 if there is no answer.
- (NSInteger)readHeaders:(NSDictionary **)headers {
    NSString *text = [self readTextUntil:"\r\n\r\n"];
    if (!text) return -1;
    NSArray *lines = [text componentsSeparatedByString:@"\r\n"];
    NSArray *words = [lines[0] componentsSeparatedByString:@" "];
    if (words.count < 2 || ![words[0] hasPrefix:@"HTTP/1."]) return 0;
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    for (NSString *line in [lines subarrayWithRange:NSMakeRange(1, lines.count - 1)]) {
        NSRange colon = [line rangeOfString:@":"];
        if (colon.location == NSNotFound) continue;
        NSString *value = [line substringFromIndex:NSMaxRange(colon)];
        result[[line substringToIndex:colon.location].lowercaseString] =
            [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    }
    *headers = result;
    return [words[1] integerValue];
}

// Gives the next `length` bytes to the owner, as they arrive.
- (BOOL)passBytes:(unsigned long long)length {
    while (length) {
        if (!_received.length && ![self readMore]) return NO;
        NSUInteger count = MIN(length, _received.length);
        NSData *part = [_received subdataWithRange:NSMakeRange(0, count)];
        [_received replaceBytesInRange:NSMakeRange(0, count) withBytes:NULL length:0];
        length -= count;
        if (self.isCancelled) return NO;
        if (self.onData) self.onData(part);
    }
    return YES;
}

- (BOOL)readBodyWithLength:(NSString *)length {
    if (length) return [self passBytes:length.longLongValue];
    // Without a length, the body ends with the connection.
    do {
        [self passBytes:_received.length];
    } while ([self readMore]);
    return YES;
}

// Each chunk starts with its length as a hexadecimal number. The last chunk has the length 0.
- (BOOL)readChunks {
    for (;;) {
        NSString *line = [self readTextUntil:"\r\n"];
        if (!line.length) return NO;
        unsigned long long length = strtoull(line.UTF8String, NULL, 16);
        if (!length) return YES;
        if (![self passBytes:length] || ![self readTextUntil:"\r\n"]) return NO;
    }
}

// ---- bytes, with or without encryption ----

- (BOOL)write:(NSData *)data {
    if (_tls) return TLSWrite(_tls, data.bytes, data.length);
    size_t sent = 0;
    while (sent < data.length) {
        ssize_t count = send(_socket, (const char *)data.bytes + sent, data.length - sent, 0);
        if (count <= 0) return NO;
        sent += count;
    }
    return YES;
}

- (ssize_t)read:(void *)buffer capacity:(size_t)capacity {
    if (_tls) return TLSRead(_tls, buffer, capacity, _timeout);
    struct pollfd entry = {_socket, POLLIN, 0};
    return poll(&entry, 1, _timeout * 1000) == 1 ? recv(_socket, buffer, capacity, 0) : -1;
}

@end
