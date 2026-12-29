// One TLS connection to a server: the TCP socket, the SecureTransport session and a small pool of
// connections that stay open. Only TAHTTP uses it.
#import <Foundation/Foundation.h>
#import <Security/SecureTransport.h>

@interface TAConnection : NSObject {
  @public
    int fd;
    SSLContextRef ssl;
    NSString *host;
    CFAbsoluteTime lastUsed; // when it went back to the pool
    double timeout;          // seconds, for each wait for data
}
// A connection from the pool that is still open, or nil. It leaves the pool.
+ (TAConnection *)idleForHost:(NSString *)host;
// Puts the connection into the pool for the next request.
- (void)keepForReuse;
// Closes the connections to YouTube that wait in the pool.
+ (void)closeIdleToYouTube;
// Opens the TCP socket to `host`. NO if there is no connection.
- (BOOL)dialPort:(NSString *)port wakeRadio:(BOOL)wakeRadio;
// Does the TLS handshake and checks the certificate. `allCiphers` permits each cipher suite.
- (OSStatus)handshakeWithAllCiphers:(BOOL)allCiphers;
- (BOOL)sendAll:(NSData *)data;
// > 0: number of bytes. 0: the server closed. -1: error or timeout.
- (ssize_t)receive:(void *)buffer capacity:(size_t)capacity;
@end
