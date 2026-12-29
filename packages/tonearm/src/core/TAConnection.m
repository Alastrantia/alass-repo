// Sockets and SecureTransport. Google still accepts the CBC suites that iOS 6 knows. The bundled
// root certificates keep the check possible after the old GlobalSign cross-signature expires in
// January 2028.
#import "TAConnection.h"
#import "TACore.h"
#import <Security/Security.h>
#include <netdb.h>
#include <netinet/tcp.h>
#include <poll.h>
#include <sys/socket.h>
#ifdef ALASS_DEV
#import "dev/TestNetwork.h"
#endif
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static NSArray *gRoots;       // the root certificates from shared/net/roots
static NSMutableArray *gIdle; // the open connections that wait for a request

// The socket read function of SecureTransport. It never blocks: the callers use poll.
static OSStatus SocketRead(SSLConnectionRef connection, void *buffer, size_t *length) {
    int fd = (int)(intptr_t)connection;
    size_t wanted = *length, received = 0;
    while (received < wanted) {
        ssize_t n = recv(fd, (char *)buffer + received, wanted - received, MSG_DONTWAIT);
        if (n > 0) {
            received += n;
            continue;
        }
        *length = received;
        if (n == 0) return errSSLClosedGraceful;
        if (errno == EINTR) continue;
        return errno == EAGAIN ? errSSLWouldBlock : errSSLClosedAbort;
    }
    *length = received;
    return noErr;
}
static OSStatus SocketWrite(SSLConnectionRef connection, const void *buffer, size_t *length) {
    int fd = (int)(intptr_t)connection;
    size_t wanted = *length, sent = 0;
    while (sent < wanted) {
        ssize_t n = send(fd, (const char *)buffer + sent, wanted - sent, 0);
        if (n > 0) {
            sent += n;
            continue;
        }
        if (n < 0 && errno == EINTR) continue;
        *length = sent;
        return errSSLClosedAbort;
    }
    *length = sent;
    return noErr;
}
// Waits until the socket has data to read. NO after `seconds`.
static BOOL WaitForData(int fd, double seconds) {
    struct pollfd entry = {fd, POLLIN, 0};
    int result;
    do
        result = poll(&entry, 1, (int)(seconds * 1000));
    while (result < 0 && errno == EINTR);
    return result > 0;
}

// The servers that answer questions about songs. The audio and the covers come from other servers.
static BOOL IsYouTube(NSString *host) {
    return [host hasSuffix:@".youtube.com"];
}

// Opens a TCP socket to the host with one address family. -1 if it fails.
static int Dial(const char *host, const char *port, int family, double timeout) {
#ifdef ALASS_DEV
    char testPort[8];
    if (TestNetworkOffline) return -1;
    if (TestNetworkServer) { // the stand-in for YouTube, see tests/common/youtube_server.py
        snprintf(testPort, sizeof testPort, "%d", TestNetworkServer);
        host = "127.0.0.1";
        port = testPort;
    }
#endif
    struct addrinfo hints = {0}, *addresses = NULL;
    hints.ai_family = family;
    hints.ai_socktype = SOCK_STREAM;
    if (getaddrinfo(host, port, &hints, &addresses) != 0) return -1;
    int fd = -1, tries = 0;
    for (struct addrinfo *address = addresses; address && tries < 3;
         address = address->ai_next, tries++) {
        fd = socket(address->ai_family, SOCK_STREAM, IPPROTO_TCP);
        if (fd < 0) continue;
        int on = 1;
        struct timeval sendTimeout = {(int)timeout, 0};
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on);
        setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &on, sizeof on);
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &sendTimeout, sizeof sendTimeout);
        // Connect without blocking, so that the wait has a limit.
        int flags = fcntl(fd, F_GETFL);
        fcntl(fd, F_SETFL, flags | O_NONBLOCK);
        int result = connect(fd, address->ai_addr, address->ai_addrlen);
        if (result < 0 && errno == EINPROGRESS) {
            struct pollfd entry = {fd, POLLOUT, 0};
            int socketError = 0;
            socklen_t errorSize = sizeof socketError;
            // Wait 2.5 s if a different address can follow, else the timeout (maximum 8 s).
            double seconds = address->ai_next && tries < 2 ? 2.5 : MIN(timeout, 8);
            result = poll(&entry, 1, (int)(seconds * 1000)) == 1 &&
                             getsockopt(fd, SOL_SOCKET, SO_ERROR, &socketError, &errorSize) == 0 &&
                             socketError == 0
                         ? 0
                         : -1;
        }
        fcntl(fd, F_SETFL, flags);
        if (result == 0) break;
        close(fd);
        fd = -1;
    }
    freeaddrinfo(addresses);
    return fd;
}

// Plain sockets do not start the cellular radio on old iOS. NSURLConnection does.
static void WakeRadio(void) {
    NSURL *url = [NSURL URLWithString:@"http://www.google.com/generate_204"];
    [NSURLConnection
        sendSynchronousRequest:[NSURLRequest requestWithURL:url
                                                cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                            timeoutInterval:8]
             returningResponse:NULL
                         error:NULL];
}

@implementation TAConnection
+ (void)initialize {
    if (self != [TAConnection class]) return;
    NSMutableArray *roots = [NSMutableArray array];
    NSMutableArray *files = [[[NSBundle mainBundle] pathsForResourcesOfType:@"cer"
                                                                inDirectory:nil] mutableCopy];
    // ALASS_CERTIFICATES: the Mac test tool has no app bundle.
    const char *certificateFolder = getenv("ALASS_CERTIFICATES");
    if (certificateFolder)
        for (NSString *file in
             [[NSFileManager defaultManager] contentsOfDirectoryAtPath:@(certificateFolder)
                                                                 error:NULL])
            [files addObject:[@(certificateFolder) stringByAppendingPathComponent:file]];
    for (NSString *path in files) {
        NSData *data = [NSData dataWithContentsOfFile:path];
        SecCertificateRef certificate =
            data ? SecCertificateCreateWithData(NULL, (__bridge CFDataRef)data) : NULL;
        if (certificate) [roots addObject:(__bridge_transfer id)certificate];
    }
    gRoots = roots;
    gIdle = [NSMutableArray array];
}
- (void)dealloc {
    if (ssl) {
        SSLClose(ssl);
        CFRelease(ssl);
    }
    if (fd >= 0) close(fd);
}

#pragma mark pool

+ (TAConnection *)idleForHost:(NSString *)wantedHost {
#ifdef ALASS_DEV
    if (TestNetworkOffline) return nil;
#endif
    @synchronized(gIdle) {
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        TAConnection *match = nil;
        for (NSInteger i = (NSInteger)gIdle.count - 1; i >= 0; i--) {
            TAConnection *connection = gIdle[i];
            // Drop it after 45 s. Data on an idle connection means that the server closed it.
            if (now - connection->lastUsed > 45 || WaitForData(connection->fd, 0)) {
                [gIdle removeObjectAtIndex:i];
                continue;
            }
            if (!match && [connection->host isEqualToString:wantedHost]) {
                match = connection;
                [gIdle removeObjectAtIndex:i];
            }
        }
        return match;
    }
}
- (void)keepForReuse {
    lastUsed = CFAbsoluteTimeGetCurrent();
    @synchronized(gIdle) {
        [gIdle addObject:self];
        if (gIdle.count > 8) [gIdle removeObjectAtIndex:0]; // keep 8 at most
    }
}

+ (void)closeIdleToYouTube {
    @synchronized(gIdle) {
        for (NSInteger i = (NSInteger)gIdle.count - 1; i >= 0; i--)
            if (IsYouTube(((TAConnection *)gIdle[i])->host)) [gIdle removeObjectAtIndex:i];
    }
}

#pragma mark connect

// A YouTube audio URL works only from the address that asked for it. NSURLConnection selects IPv4
// or IPv6 for each connection, so this code uses one family: IPv4 if the host has it.
- (BOOL)dialPort:(NSString *)port wakeRadio:(BOOL)wakeRadio {
    fd = Dial(host.UTF8String, port.UTF8String, AF_INET, timeout);
    if (fd < 0) fd = Dial(host.UTF8String, port.UTF8String, AF_INET6, timeout);
    if (fd < 0 && wakeRadio) {
        WakeRadio();
        fd = Dial(host.UTF8String, port.UTF8String, AF_INET, timeout);
    }
    return fd >= 0;
}

// RSA certificates are much faster to check than ECDSA certificates on the A4 chip. Each iOS 6
// device has AES-128-CBC-SHA. So the first handshake permits only these four suites. The last two
// have no elliptic curves: the A4 chip needs 3 ms for them, and 33 ms for the first two.
static void EnableFastCiphers(SSLContextRef context, BOOL onlyFastest) {
    SSLCipherSuite wanted[] = {0xC013, 0xC014, 0x002F, 0x0035}, supported[256], enabled[4];
    size_t supportedCount = 256, enabledCount = 0;
    if (SSLGetSupportedCiphers(context, supported, &supportedCount) == noErr)
        for (int i = onlyFastest ? 2 : 0; i < 4; i++)
            for (size_t j = 0; j < supportedCount; j++)
                if (supported[j] == wanted[i]) {
                    enabled[enabledCount++] = wanted[i];
                    break;
                }
    if (enabledCount) SSLSetEnabledCiphers(context, enabled, enabledCount);
}
// Checks the certificate chain of the server, with the bundled roots and the system roots.
- (OSStatus)checkCertificate {
    SecTrustRef trust = NULL;
    SecTrustResultType result = kSecTrustResultInvalid;
    SSLCopyPeerTrust(ssl, &trust);
    if (!trust) return errSSLXCertChainInvalid;
    if (gRoots.count) {
        SecTrustSetAnchorCertificates(trust, (__bridge CFArrayRef)gRoots);
        SecTrustSetAnchorCertificatesOnly(trust, false);
    }
    SecPolicyRef policy = SecPolicyCreateSSL(true, (__bridge CFStringRef)host);
    SecTrustSetPolicies(trust, policy);
    CFRelease(policy);
    OSStatus status = SecTrustEvaluate(trust, &result);
    CFRelease(trust);
    if (status != noErr ||
        (result != kSecTrustResultProceed && result != kSecTrustResultUnspecified)) {
        TALog(@"certificate of %@ rejected (%d)", host, (int)result);
        return errSSLXCertChainInvalid;
    }
    return noErr;
}
// YouTube measures how long the client needs for its answer in the handshake. If that is more than
// about 15 ms, YouTube takes the client for a bot behind a proxy, and no song plays on this
// connection. So for YouTube, the certificate check comes after the handshake. It is still before
// the first request.
- (OSStatus)handshakeWithAllCiphers:(BOOL)allCiphers {
#ifdef ALASS_DEV
    if (TestNetworkServer) return noErr; // no TLS: `ssl` stays NULL
#endif
    SSLContextRef context = SSLCreateContext(NULL, kSSLClientSide, kSSLStreamType);
    ssl = context;
    SSLSetIOFuncs(context, SocketRead, SocketWrite);
    SSLSetConnection(context, (SSLConnectionRef)(intptr_t)fd);
    SSLSetPeerDomainName(context, host.UTF8String, strlen(host.UTF8String));
    SSLSetProtocolVersionMin(context, kTLSProtocol1);
    SSLSetProtocolVersionMax(context, kTLSProtocol12);
    // The handshake stops for the certificate check, which this class does itself.
    SSLSetSessionOption(context, kSSLSessionOptionBreakOnServerAuth, true);
    BOOL checkLater = IsYouTube(host) && !allCiphers;
    if (!allCiphers) EnableFastCiphers(context, checkLater);
    CFAbsoluteTime end = CFAbsoluteTimeGetCurrent() + 15; // seconds
    for (;;) {
        OSStatus status = SSLHandshake(context);
        if (status == errSSLWouldBlock) {
            double left = end - CFAbsoluteTimeGetCurrent();
            if (left <= 0 || !WaitForData(fd, left)) return errSSLClosedAbort;
            continue;
        }
        if (status == noErr && checkLater) return [self checkCertificate];
        if (status != errSSLServerAuthCompleted) return status;
        if (checkLater) continue;
        OSStatus trustStatus = [self checkCertificate];
        if (trustStatus != noErr) return trustStatus;
    }
}

#pragma mark data

- (OSStatus)write:(const char *)bytes length:(size_t)length written:(size_t *)written {
    if (ssl) return SSLWrite(ssl, bytes, length, written);
    *written = length; // no TLS, only in the tests
    return SocketWrite((SSLConnectionRef)(intptr_t)fd, bytes, written);
}
- (OSStatus)read:(void *)buffer length:(size_t)length received:(size_t *)received {
    if (ssl) return SSLRead(ssl, buffer, length, received);
    *received = length;
    return SocketRead((SSLConnectionRef)(intptr_t)fd, buffer, received);
}
- (BOOL)sendAll:(NSData *)data {
    size_t sent = 0;
    while (sent < data.length) {
        size_t written = 0;
        const char *rest = (const char *)data.bytes + sent;
        OSStatus status = [self write:rest length:data.length - sent written:&written];
        sent += written;
        if (status != noErr && status != errSSLWouldBlock) return NO;
    }
    return YES;
}
- (ssize_t)receive:(void *)buffer capacity:(size_t)capacity {
    for (;;) {
        size_t received = 0;
        OSStatus status = [self read:buffer length:capacity received:&received];
        if (received) return received;
        if (status == errSSLWouldBlock) {
            if (!WaitForData(fd, timeout)) return -1;
            continue;
        }
        if (status == noErr) continue;
        return status == errSSLClosedGraceful || status == errSSLClosedNoNotify ? 0 : -1;
    }
}
@end
