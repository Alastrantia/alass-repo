#import "PRLKeyServer.h"
#import "PRLCore.h"
#import <CommonCrypto/CommonCrypto.h>
#import <Security/Security.h>
#import <arpa/inet.h>
#import <ifaddrs.h>
#import <sys/socket.h>
#import <unistd.h>

enum {
    FirstPort = 8080,
    PortCount = 10,
    LargestRequest = 8192,
    CodeLength = 12,
    KeyRounds = 20000
};

// Without I, O, 0 and 1: they look the same as other letters.
static const char Letters[] = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

// ---- encryption (res/computer.html does the same in JavaScript) ----

static NSData *HMAC(NSData *key, NSData *data) {
    NSMutableData *result = [NSMutableData dataWithLength:CC_SHA256_DIGEST_LENGTH];
    CCHmac(kCCHmacAlgSHA256, key.bytes, key.length, data.bytes, data.length, result.mutableBytes);
    return result;
}

static NSData *DataOfHex(NSString *hex) {
    NSMutableData *data = [NSMutableData data];
    for (NSUInteger i = 0; i + 1 < hex.length; i += 2) {
        unsigned value = 0;
        [[NSScanner scannerWithString:[hex substringWithRange:NSMakeRange(i, 2)]]
            scanHexInt:&value];
        uint8_t byte = value;
        [data appendBytes:&byte length:1];
    }
    return data;
}

static NSString *HexOfData(NSData *data) {
    NSMutableString *hex = [NSMutableString string];
    const uint8_t *bytes = data.bytes;
    for (NSUInteger i = 0; i < data.length; i++)
        [hex appendFormat:@"%02x", bytes[i]];
    return hex;
}

static NSData *RandomData(size_t length) {
    NSMutableData *data = [NSMutableData dataWithLength:length];
    if (SecRandomCopyBytes(kSecRandomDefault, length, data.mutableBytes)) return nil;
    return data;
}

// Compares all bytes, so that the time does not show how many of them are correct.
static BOOL IsSame(NSData *a, NSData *b) {
    if (a.length != b.length) return NO;
    uint8_t difference = 0;
    for (NSUInteger i = 0; i < a.length; i++)
        difference |= ((uint8_t *)a.bytes)[i] ^ ((uint8_t *)b.bytes)[i];
    return !difference;
}

static NSString *Decrypted(NSData *secret, NSData *mark, NSString *code, NSData *salt) {
    NSString *letters = [code stringByReplacingOccurrencesOfString:@"-" withString:@""];
    NSMutableData *keys = [NSMutableData dataWithLength:64];
    CCKeyDerivationPBKDF(kCCPBKDF2, letters.UTF8String, letters.length, salt.bytes, salt.length,
                         kCCPRFHmacAlgSHA256, KeyRounds, keys.mutableBytes, keys.length);
    NSData *textKey = [keys subdataWithRange:NSMakeRange(0, 32)],
           *markKey = [keys subdataWithRange:NSMakeRange(32, 32)];
    if (!IsSame(HMAC(markKey, secret), mark)) return nil;
    NSMutableData *text = [secret mutableCopy];
    uint8_t *bytes = text.mutableBytes;
    for (NSUInteger start = 0; start < text.length; start += 32) {
        uint8_t number = start / 32;
        NSData *block = HMAC(textKey, [NSData dataWithBytes:&number length:1]);
        for (NSUInteger i = 0; i < 32 && start + i < text.length; i++)
            bytes[start + i] ^= ((uint8_t *)block.bytes)[i];
    }
    return [[NSString alloc] initWithData:text encoding:NSUTF8StringEncoding];
}

// ---- network ----

static NSString *WiFiAddress(void) {
#if TARGET_OS_MACCATALYST
    return @"127.0.0.1"; // for the tests
#endif
    struct ifaddrs *list = NULL;
    NSString *result = nil;
    if (getifaddrs(&list)) return nil;
    for (struct ifaddrs *item = list; item; item = item->ifa_next)
        if (item->ifa_addr && item->ifa_addr->sa_family == AF_INET &&
            !strcmp(item->ifa_name, "en0"))
            result = @(inet_ntoa(((struct sockaddr_in *)item->ifa_addr)->sin_addr));
    freeifaddrs(list);
    return result;
}

static int OpenPort(int *port) {
    for (*port = FirstPort; *port < FirstPort + PortCount; (*port)++) {
        int server = socket(AF_INET, SOCK_STREAM, 0), yes = 1;
        if (server < 0) return -1;
        setsockopt(server, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof yes);
        struct sockaddr_in address = {.sin_family = AF_INET, .sin_port = htons(*port)};
        if (!bind(server, (struct sockaddr *)&address, sizeof address) && !listen(server, 4))
            return server;
        close(server);
    }
    return -1;
}

// Reads the head and the body of a request. nil if it is too long or not complete.
static NSString *ReadRequest(int client, NSString **body) {
    NSMutableData *data = [NSMutableData data];
    NSData *emptyLine = [NSData dataWithBytes:"\r\n\r\n" length:4];
    char buffer[2048];
    while (data.length < LargestRequest) {
        ssize_t count = recv(client, buffer, sizeof buffer, 0);
        if (count <= 0) return nil;
        [data appendBytes:buffer length:count];
        NSRange end = [data rangeOfData:emptyLine options:0 range:NSMakeRange(0, data.length)];
        if (end.location == NSNotFound) continue;
        NSString *head =
            [[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(0, end.location)]
                                  encoding:NSUTF8StringEncoding];
        NSRange length = [head rangeOfString:@"content-length:" options:NSCaseInsensitiveSearch];
        NSInteger needed = length.location == NSNotFound
                               ? 0
                               : [[head substringFromIndex:NSMaxRange(length)] integerValue];
        if (needed < 0 || needed > LargestRequest) return nil;
        if (data.length < NSMaxRange(end) + needed) continue;
        *body = [[NSString alloc]
            initWithData:[data subdataWithRange:NSMakeRange(NSMaxRange(end), needed)]
                encoding:NSUTF8StringEncoding];
        return head;
    }
    return nil;
}

static void Answer(int client, NSString *status, NSString *type, NSData *body) {
    NSString *head =
        [NSString stringWithFormat:@"HTTP/1.1 %@\r\nContent-Type: %@\r\nContent-Length: %lu\r\n"
                                   @"Cache-Control: no-store\r\nConnection: close\r\n\r\n",
                                   status, type, (unsigned long)body.length];
    NSMutableData *data = [[head dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
    [data appendData:body];
    for (NSUInteger sent = 0; sent < data.length;) {
        ssize_t count = send(client, (char *)data.bytes + sent, data.length - sent, 0);
        if (count <= 0) return;
        sent += count;
    }
}

@implementation PRLKeyServer {
    int _server;
    NSData *_salt;
    BOOL _hasKey;
}

- (BOOL)start {
    NSString *host = WiFiAddress();
    NSData *random = RandomData(CodeLength);
    _salt = RandomData(16);
    int port = 0;
    if (!host || !random || !_salt || (_server = OpenPort(&port)) < 0) return NO;
    NSMutableString *code = [NSMutableString string];
    for (int i = 0; i < CodeLength; i++) {
        if (i && i % 4 == 0) [code appendString:@"-"];
        [code appendFormat:@"%c", Letters[((uint8_t *)random.bytes)[i] % 32]];
    }
    _code = code;
    _address = [NSString stringWithFormat:@"http://%@:%d", host, port];
    int server = _server;
    PRLBackground(^{ [self serve:server]; });
    return YES;
}

- (void)stop {
    if (_server <= 0) return;
    shutdown(_server, SHUT_RDWR); // this ends the loop in `serve:`
    close(_server);
    _server = 0;
}

- (void)serve:(int)server {
    int client;
    while ((client = accept(server, NULL, NULL)) >= 0) {
        @autoreleasepool {
            struct timeval limit = {5, 0};
            int yes = 1;
            setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &limit, sizeof limit);
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof yes);
            NSString *body = nil, *head = ReadRequest(client, &body);
            if ([head hasPrefix:@"GET / "])
                [self sendPageTo:client];
            else if ([head hasPrefix:@"POST /key "])
                [self takeKey:body from:client];
            else if (head)
                Answer(client, @"404 Not Found", @"text/plain", [NSData data]);
            close(client);
        }
    }
}

- (void)sendPageTo:(int)client {
    NSString *path = [[NSBundle mainBundle] pathForResource:@"computer" ofType:@"html"];
    NSMutableString *page = [NSMutableString stringWithContentsOfFile:path
                                                             encoding:NSUTF8StringEncoding
                                                                error:NULL];
    // {{Text}} in the page becomes the text in the language of the phone.
    NSRange start;
    while ((start = [page rangeOfString:@"{{"]).length) {
        NSRange end =
            [page rangeOfString:@"}}"
                        options:0
                          range:NSMakeRange(start.location, page.length - start.location)];
        NSRange inside = NSMakeRange(NSMaxRange(start), end.location - NSMaxRange(start));
        [page replaceCharactersInRange:NSUnionRange(start, end)
                            withString:Tr([page substringWithRange:inside])];
    }
    [page replaceOccurrencesOfString:@"SALT"
                          withString:HexOfData(_salt)
                             options:0
                               range:NSMakeRange(0, page.length)];
    Answer(client, @"200 OK", @"text/html; charset=utf-8",
           [page dataUsingEncoding:NSUTF8StringEncoding]);
}

- (void)takeKey:(NSString *)body from:(int)client {
    // The body is: encrypted key, space, mark. Both are hexadecimal.
    NSArray *parts = [body componentsSeparatedByString:@" "];
    NSString *key =
        parts.count == 2 ? Decrypted(DataOfHex(parts[0]), DataOfHex(parts[1]), _code, _salt) : nil;
    BOOL isCorrect = key.length && !_hasKey;
    Answer(client, isCorrect ? @"200 OK" : @"403 Forbidden", @"text/plain", [NSData data]);
    if (!isCorrect) return;
    _hasKey = YES;
    PRLMain(^{
        [self stop];
        if (_onKey) _onKey(PRLTrimmed(key));
    });
}

@end
