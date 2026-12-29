// connection PORT: opens a TAConnection to "www.youtube.com", which is a server on this computer.
// It sends a request only if the handshake succeeds. It prints the status of the handshake.
#import "TAConnection.h"
#include <arpa/inet.h>
#include <sys/socket.h>
#include <unistd.h>

int TestNetworkServer = 0;
BOOL TestNetworkOffline = NO;

int main(int argc, char **argv) {
    @autoreleasepool {
        TAConnection *connection = [TAConnection new];
        struct sockaddr_in address = {.sin_family = AF_INET,
                                      .sin_port = htons(atoi(argv[1])),
                                      .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
        connection->host = @"www.youtube.com";
        connection->timeout = 5;
        connection->fd = socket(AF_INET, SOCK_STREAM, 0);
        if (connect(connection->fd, (struct sockaddr *)&address, sizeof address)) return 1;
        OSStatus status = [connection handshakeWithAllCiphers:NO];
        if (status == noErr) [connection sendAll:[NSData dataWithBytes:"secret" length:6]];
        printf("%d\n", (int)status);
    }
    return 0;
}
