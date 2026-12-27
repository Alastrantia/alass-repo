#import "APHubClient.h"
#import "../hub/hub_protocol.h"
#include <errno.h>
#include <fcntl.h>
#include <sys/socket.h>
#include <sys/un.h>

@implementation APHubClient {
    int _socket; // -1 if there is no connection
    dispatch_source_t _reader;
    NSMutableData *_received;
}

- (id)init {
    if ((self = [super init])) {
        _socket = -1;
        _received = [NSMutableData data];
    }
    return self;
}

- (void)start {
    if (_socket >= 0) return;
    int newSocket = socket(AF_UNIX, SOCK_STREAM, 0);
    if (newSocket < 0) return;
    struct sockaddr_un name = {.sun_family = AF_UNIX, .sun_path = HUB_SOCKET};
    if (connect(newSocket, (void *)&name, sizeof name)) {
        close(newSocket);
        [self performSelector:@selector(start) withObject:nil afterDelay:3];
        return;
    }
    int on = 1;
    setsockopt(newSocket, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on);
    fcntl(newSocket, F_SETFL, O_NONBLOCK);
    _socket = newSocket;
    _received.length = 0;

    __weak APHubClient *weakSelf = self;
    _reader =
        dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, newSocket, 0, dispatch_get_main_queue());
    dispatch_source_set_event_handler(_reader, ^{ [weakSelf read]; });
    dispatch_source_set_cancel_handler(_reader, ^{ close(newSocket); });
    dispatch_resume(_reader);
    [_delegate hubDidConnect];
}

- (void)stop {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [self close];
}

- (void)close {
    if (_reader) dispatch_source_cancel(_reader); // this closes the socket
    _reader = nil;
    _socket = -1;
}

- (void)read {
    uint8_t buffer[4096];
    ssize_t count = read(_socket, buffer, sizeof buffer);
    if (count < 0 && (errno == EAGAIN || errno == EINTR)) return;
    if (count <= 0) {
        [self close];
        [_delegate hubDidDisappear];
        [self performSelector:@selector(start) withObject:nil afterDelay:2];
        return;
    }
    [_received appendBytes:buffer length:count];
    while (_received.length >= HUB_HEADER_SIZE) {
        const uint8_t *bytes = _received.bytes;
        uint8_t type = bytes[0];
        NSUInteger length = bytes[1] | bytes[2] << 8;
        if (_received.length < HUB_HEADER_SIZE + length) return; // the rest comes later
        NSData *data = [_received subdataWithRange:NSMakeRange(HUB_HEADER_SIZE, length)];
        NSRange message = NSMakeRange(0, HUB_HEADER_SIZE + length);
        [_received replaceBytesInRange:message withBytes:NULL length:0];
        [_delegate hubDidSendMessage:type data:data];
    }
}

- (void)sendMessage:(uint8_t)type bytes:(const void *)bytes length:(int)length {
    if (_socket < 0 || length > HUB_MAX_DATA) return;
    uint8_t message[HUB_HEADER_SIZE + HUB_MAX_DATA] = {type, length, length >> 8};
    memcpy(message + HUB_HEADER_SIZE, bytes, length);
    write(_socket, message, HUB_HEADER_SIZE + length);
}

@end
