// A small HTTP/1.1 client on TAConnection. NSURLConnection cannot do this job: a YouTube audio URL
// works only from the address that asked for it (see TAConnection.m).
// It has keep-alive, redirects, chunked and gzip answers, and cancel.
#import "TACore.h"
#import "TAConnection.h"
#include <sys/socket.h>
#include <zlib.h>

#define CHUNK_BUFFER 32768 // bytes of the read buffer

@implementation TAHTTP {
    NSURLRequest *_request;
    TAConnection *_connection; // the connection of the current exchange
    BOOL _cancelled;
}

static dispatch_queue_t gQueue; // for the requests of send:done:

+ (void)initialize {
    if (self != [TAHTTP class]) return;
    gQueue = dispatch_queue_create("tonearm.http", DISPATCH_QUEUE_CONCURRENT);
}
+ (TAHTTP *)send:(NSURLRequest *)request
            done:(void (^)(NSData *, NSHTTPURLResponse *, NSError *))done {
    TAHTTP *http = [TAHTTP new];
    http->_request = request;
    dispatch_async(gQueue, ^{
        @autoreleasepool {
            NSHTTPURLResponse *response;
            NSError *error;
            NSData *data = [http run:&response error:&error];
            done(data, response, error);
        }
    });
    return http;
}
+ (NSData *)sync:(NSURLRequest *)request
        response:(NSHTTPURLResponse **)response
           error:(NSError **)error {
    TAHTTP *http = [TAHTTP new];
    http->_request = request;
    return [http run:response error:error];
}
// The shutdown of the socket stops a read or a write that is in progress.
- (void)cancel {
    @synchronized(self) {
        _cancelled = YES;
        if (_connection) shutdown(_connection->fd, SHUT_RDWR);
    }
}

// An error in the URL domain, with a text for the user.
static NSError *NetworkError(int code) {
    NSString *message =
        code == NSURLErrorCannotConnectToHost ? Tr(@"No connection to the internet.")
        : code == NSURLErrorServerCertificateUntrusted
            ? Tr(@"The server's certificate could not be verified. Check the date in Settings.")
        : code == NSURLErrorCancelled ? @"Cancelled"
                                      : Tr(@"The connection was lost.");
    return [NSError errorWithDomain:NSURLErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey : message}];
}

#pragma mark connection

// Makes the connection the current one, so that cancel can stop it. NO if the request is cancelled.
- (BOOL)useConnection:(TAConnection *)connection {
    @synchronized(self) {
        if (_cancelled) return NO;
        _connection = connection;
    }
    return YES;
}
// Opens a new connection. The first try uses the fast ciphers, the second try uses all ciphers.
- (TAConnection *)openConnection:(NSURL *)url error:(int *)errorCode {
    NSString *port = url.port ? url.port.stringValue : @"443";
    for (int allCiphers = 0; allCiphers < 2; allCiphers++) {
        TAConnection *connection = [TAConnection new];
        connection->host = url.host;
        connection->fd = -1;
        connection->timeout = _request.timeoutInterval;
        if (![connection dialPort:port wakeRadio:!allCiphers]) {
            *errorCode = NSURLErrorCannotConnectToHost;
            return nil;
        }
        if (![self useConnection:connection]) {
            *errorCode = NSURLErrorCancelled;
            return nil;
        }
        OSStatus status = [connection handshakeWithAllCiphers:allCiphers];
        if (status == noErr) return connection;
        @synchronized(self) {
            _connection = nil;
        }
        TALog(@"TLS with %@: %d%@", url.host, (int)status,
              allCiphers ? @"" : @", trying all ciphers");
        *errorCode = status == errSSLXCertChainInvalid ? NSURLErrorServerCertificateUntrusted
                                                       : NSURLErrorSecureConnectionFailed;
        if (status == errSSLXCertChainInvalid) return nil;
    }
    return nil;
}

#pragma mark request

static NSData *Gunzip(NSData *compressed) {
    z_stream stream = {0};
    stream.next_in = (Bytef *)compressed.bytes;
    stream.avail_in = (uInt)compressed.length;
    if (inflateInit2(&stream, 16 + MAX_WBITS) != Z_OK) return nil; // 16: the gzip format
    NSMutableData *output = [NSMutableData dataWithLength:compressed.length * 6 + 4096];
    int result;
    do {
        if (stream.total_out >= output.length) output.length += output.length / 2;
        stream.next_out = (Bytef *)output.mutableBytes + stream.total_out;
        stream.avail_out = (uInt)(output.length - stream.total_out);
        result = inflate(&stream, Z_NO_FLUSH);
    } while (result == Z_OK);
    output.length = stream.total_out;
    inflateEnd(&stream);
    return result == Z_STREAM_END ? output : nil;
}

// One request on one connection, from the pool or new. Returns the body, or nil with `*errorCode`.
// `*reused` tells if the connection came from the pool.
- (NSData *)attempt:(NSURL *)url
              fresh:(BOOL)fresh
               head:(NSDictionary **)head
             status:(int *)status
             reused:(BOOL *)reused
          errorCode:(int *)errorCode {
    TAConnection *connection = fresh ? nil : [TAConnection idleForHost:url.host];
    *reused = connection != nil;
    if (connection) {
        connection->timeout = _request.timeoutInterval;
        if (![self useConnection:connection]) {
            *errorCode = NSURLErrorCancelled;
            return nil;
        }
    } else
        connection = [self openConnection:url error:errorCode];
    if (!connection) return nil;
    BOOL keep = NO;
    NSData *body = [self exchange:connection url:url head:head status:status keep:&keep];
    BOOL cancelled;
    @synchronized(self) {
        _connection = nil;
        cancelled = _cancelled;
    }
    if (cancelled) {
        *errorCode = NSURLErrorCancelled;
        return nil;
    }
    if (body && keep) [connection keepForReuse];
    if (!body) *errorCode = NSURLErrorNetworkConnectionLost;
    return body;
}
- (NSData *)run:(NSHTTPURLResponse **)response error:(NSError **)error {
    NSURL *url = _request.URL;
    int errorCode = 0;
    for (int hop = 0; hop < 6; hop++) { // 5 redirects at most
        NSDictionary *head = nil;
        int status = 0;
        NSData *body = nil;
        // The server can close a connection while it is in the pool. Then try a new one, one time.
        for (int fresh = 0; fresh < 2 && !body; fresh++) {
            BOOL reused = NO;
            body = [self attempt:url
                           fresh:fresh
                            head:&head
                          status:&status
                          reused:&reused
                       errorCode:&errorCode];
            if (!body && (!reused || errorCode != NSURLErrorNetworkConnectionLost)) break;
        }
        if (!body) {
            if (error) *error = NetworkError(errorCode ?: NSURLErrorNetworkConnectionLost);
            return nil;
        }
        NSString *location = head[@"location"];
        if (status >= 301 && status <= 308 && status != 304 && location) {
            url = [NSURL URLWithString:location relativeToURL:url].absoluteURL;
            continue;
        }
        if ([head[@"content-encoding"] isEqualToString:@"gzip"]) {
            body = Gunzip(body);
            if (!body) {
                if (error) *error = NetworkError(NSURLErrorNetworkConnectionLost);
                return nil;
            }
        }
        if (response)
            *response = [[NSHTTPURLResponse alloc] initWithURL:url
                                                    statusCode:status
                                                   HTTPVersion:@"HTTP/1.1"
                                                  headerFields:head];
        return body;
    }
    if (error) *error = NetworkError(NSURLErrorHTTPTooManyRedirects);
    return nil;
}

// The request line, the header fields and the body, ready to send.
- (NSData *)requestData:(NSURL *)url {
    // -path would remove the percent escapes, so ask Core Foundation.
    CFStringRef copiedPath = CFURLCopyPath((__bridge CFURLRef)url);
    NSString *path = copiedPath ? CFBridgingRelease(copiedPath) : @"/";
    if (!path.length) path = @"/";
    if (url.query) path = [path stringByAppendingFormat:@"?%@", url.query];
    NSString *method = _request.HTTPMethod ?: @"GET";
    NSMutableString *text = [NSMutableString
        stringWithFormat:@"%@ %@ HTTP/1.1\r\nHost: %@\r\nAccept: */*\r\nConnection: keep-alive\r\n",
                         method, path, url.host];
    NSDictionary *fields = _request.allHTTPHeaderFields;
    for (NSString *name in fields)
        [text appendFormat:@"%@: %@\r\n", name, fields[name]];
    // A part of a file must not be compressed.
    if (!fields[@"Range"]) [text appendString:@"Accept-Encoding: gzip\r\n"];
    if (_request.HTTPBody)
        [text appendFormat:@"Content-Length: %u\r\n", (unsigned)_request.HTTPBody.length];
    [text appendString:@"\r\n"];
    NSMutableData *data = [[text dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
    if (_request.HTTPBody) [data appendData:_request.HTTPBody];
    return data;
}
// Splits the header block into the status code and the fields (names in lower case).
static NSMutableDictionary *ParseHead(NSData *block, int *status) {
    NSString *text = [[NSString alloc] initWithData:block encoding:NSISOLatin1StringEncoding];
    NSArray *lines = [text componentsSeparatedByString:@"\r\n"];
    NSArray *statusLine = [lines[0] componentsSeparatedByString:@" "];
    *status = statusLine.count > 1 ? [statusLine[1] intValue] : 0;
    NSMutableDictionary *head = [NSMutableDictionary dictionary];
    for (NSUInteger i = 1; i < lines.count; i++) {
        NSRange colon = [lines[i] rangeOfString:@":"];
        if (colon.location != NSNotFound)
            head[[[lines[i] substringToIndex:colon.location] lowercaseString]] =
                [[lines[i] substringFromIndex:colon.location + 1]
                    stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    }
    return head;
}

// The three body readers. `input` holds the bytes that came with the header.
static NSData *ReadChunkedBody(TAConnection *connection, NSMutableData *input, char *buffer) {
    NSMutableData *body = [NSMutableData data];
    NSUInteger position = 0; // of the next chunk in `input`
    for (;;) {
        NSRange lineEnd = position < input.length
                              ? [input rangeOfData:[NSData dataWithBytes:"\r\n" length:2]
                                           options:0
                                             range:NSMakeRange(position, input.length - position)]
                              : NSMakeRange(NSNotFound, 0);
        if (lineEnd.location != NSNotFound) {
            char hex[20] = {0};
            [input getBytes:hex range:NSMakeRange(position, MIN(lineEnd.location - position, 19u))];
            NSUInteger size = strtoul(hex, NULL, 16), start = NSMaxRange(lineEnd);
            if (input.length >= start + size + 2) { // the chunk and its CR LF are complete
                if (!size) return body;
                [body appendBytes:(const char *)input.bytes + start length:size];
                position = start + size + 2;
                if (position > 262144) { // drop the used bytes, to save memory
                    [input replaceBytesInRange:NSMakeRange(0, position) withBytes:NULL length:0];
                    position = 0;
                }
                continue;
            }
        }
        ssize_t n = [connection receive:buffer capacity:CHUNK_BUFFER];
        if (n <= 0) return nil;
        [input appendBytes:buffer length:n];
    }
}
static NSData *ReadSizedBody(TAConnection *connection, NSMutableData *input, NSUInteger length) {
    NSUInteger received = MIN(input.length, length);
    input.length = length;
    while (received < length) {
        ssize_t n = [connection receive:(char *)input.mutableBytes + received
                               capacity:length - received];
        if (n <= 0) return nil;
        received += n;
    }
    return input;
}
// A body without a length ends when the server closes.
static NSData *ReadBodyToClose(TAConnection *connection, NSMutableData *input, char *buffer) {
    ssize_t n;
    while ((n = [connection receive:buffer capacity:CHUNK_BUFFER]) > 0)
        [input appendBytes:buffer length:n];
    return n == 0 ? input : nil;
}

// Sends the request and reads the answer. nil if the connection fails.
- (NSData *)exchange:(TAConnection *)connection
                 url:(NSURL *)url
                head:(NSDictionary **)outHead
              status:(int *)status
                keep:(BOOL *)keep {
    if (![connection sendAll:[self requestData:url]]) return nil;

    NSMutableData *input = [NSMutableData data];
    char *buffer = malloc(CHUNK_BUFFER);
    NSData *result = nil;
    NSRange headEnd;
    do { // the header block
        ssize_t n = [connection receive:buffer capacity:CHUNK_BUFFER];
        if (n <= 0 || input.length > 200000) { // too large for a header
            free(buffer);
            return nil;
        }
        [input appendBytes:buffer length:n];
        headEnd = [input rangeOfData:[NSData dataWithBytes:"\r\n\r\n" length:4]
                             options:0
                               range:NSMakeRange(0, input.length)];
    } while (headEnd.location == NSNotFound);
    NSDictionary *head =
        ParseHead([input subdataWithRange:NSMakeRange(0, headEnd.location)], status);
    *outHead = head;
    *keep = ![[head[@"connection"] lowercaseString] isEqualToString:@"close"];
    [input replaceBytesInRange:NSMakeRange(0, NSMaxRange(headEnd)) withBytes:NULL length:0];
    if (*status == 204 || *status == 304) // these answers have no body
        result = [NSData data];
    else if ([[head[@"transfer-encoding"] lowercaseString] isEqualToString:@"chunked"])
        result = ReadChunkedBody(connection, input, buffer);
    else if (head[@"content-length"])
        result =
            ReadSizedBody(connection, input, (NSUInteger)[head[@"content-length"] longLongValue]);
    else {
        *keep = NO;
        result = ReadBodyToClose(connection, input, buffer);
    }
    free(buffer);
    return result;
}
@end
