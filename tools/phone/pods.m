// A command for the phone. It talks to the hub in BTServer (packages/airpods/src/hub).
//
//   pods list            the paired Bluetooth devices
//   pods watch SECONDS   show all messages from the hub
//   pods send HEX…       send packets to the AirPods, then show the answers
//   pods fake FILE       act as if AirPods did what is in the file, see tests/common/airpods
#import <Foundation/Foundation.h>
#include "../../packages/airpods/src/hub/hub_protocol.h"
#include <dlfcn.h>
#include <poll.h>
#include <sys/socket.h>
#include <sys/un.h>

@interface BluetoothDevice : NSObject
- (NSString *)name;
- (NSString *)address;
- (BOOL)connected;
- (unsigned)connectedServices;
@end

@interface BluetoothManager : NSObject
+ (id)sharedInstance;
- (BOOL)available;
- (NSArray *)pairedDevices;
@end

// ---- the hub ----

static int ConnectToHub(void) {
    int hub = socket(AF_UNIX, SOCK_STREAM, 0);
    struct sockaddr_un name = {.sun_family = AF_UNIX, .sun_path = HUB_SOCKET};
    if (connect(hub, (void *)&name, sizeof name)) {
        perror("cannot connect to the hub");
        exit(1);
    }
    return hub;
}

static void Send(int hub, uint8_t type, NSData *data) {
    uint8_t header[HUB_HEADER_SIZE] = {type, data.length, data.length >> 8};
    NSMutableData *message = [NSMutableData dataWithBytes:header length:sizeof header];
    [message appendData:data];
    write(hub, message.bytes, message.length);
}

// Read "04 00 04" or "040004" or "04:00:04".
static NSData *BytesFromHex(NSString *text) {
    NSMutableData *bytes = [NSMutableData data];
    NSString *digits = [[text
        componentsSeparatedByCharactersInSet:[NSCharacterSet alphanumericCharacterSet].invertedSet]
        componentsJoinedByString:@""];
    for (NSUInteger i = 0; i + 2 <= digits.length; i += 2) {
        uint8_t byte = strtoul([digits substringWithRange:NSMakeRange(i, 2)].UTF8String, NULL, 16);
        [bytes appendBytes:&byte length:1];
    }
    return bytes;
}

static void PrintMessage(uint8_t type, const uint8_t *data, int length) {
    printf("%.2f %c", fmod(CFAbsoluteTimeGetCurrent(), 1000), type);
    for (int i = 0; i < length; i++)
        printf(" %02x", data[i]);
    printf("\n");
    fflush(stdout);
}

static void Watch(int hub, double seconds) {
    uint8_t buffer[4 * (HUB_HEADER_SIZE + HUB_MAX_DATA)];
    int count = 0;
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (end.timeIntervalSinceNow > 0) {
        struct pollfd event = {hub, POLLIN};
        if (poll(&event, 1, 200) <= 0) continue;
        ssize_t added = read(hub, buffer + count, sizeof buffer - count);
        if (added <= 0) {
            printf("the hub stopped\n");
            return;
        }
        count += added;
        while (count >= HUB_HEADER_SIZE) {
            int length = buffer[1] | buffer[2] << 8, size = HUB_HEADER_SIZE + length;
            if (count < size) break; // the rest comes later
            PrintMessage(buffer[0], buffer + HUB_HEADER_SIZE, length);
            count -= size;
            memmove(buffer, buffer + size, count);
        }
    }
}

// ---- commands ----

static void ListDevices(void) {
    dlopen("/System/Library/PrivateFrameworks/BluetoothManager.framework/BluetoothManager",
           RTLD_NOW);
    BluetoothManager *manager = [NSClassFromString(@"BluetoothManager") sharedInstance];
    for (int i = 0; i < 30 && ![manager available]; i++) // it needs a moment to start
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.1]];
    for (BluetoothDevice *device in [manager pairedDevices]) {
        printf("%s  %s  %s, services %#x\n", device.address.UTF8String, device.name.UTF8String,
               device.connected ? "connected" : "not connected", device.connectedServices);
    }
}

// Each line of the file is one step: "open ADDRESS", "down [REASON]", "wait SECONDS" or a packet.
static void PlayFile(int hub, NSString *path) {
    NSString *text = [NSString stringWithContentsOfFile:path
                                               encoding:NSUTF8StringEncoding
                                                  error:NULL];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        NSRange space = [line rangeOfString:@" "];
        NSString *command = space.length ? [line substringToIndex:space.location] : line;
        NSString *value = space.length ? [line substringFromIndex:NSMaxRange(space)] : @"";
        if (!line.length || [line hasPrefix:@"#"]) {
            continue;
        } else if ([command isEqual:@"open"]) {
            NSMutableData *message = [BytesFromHex(value) mutableCopy];
            [message appendBytes:"\xa0\x02" length:2]; // the maximum packet size, 672
            Send(hub, HubFakeOpen, message);
        } else if ([command isEqual:@"down"]) {
            Send(hub, HubFakeClose, BytesFromHex(value));
        } else if ([command isEqual:@"wait"]) {
            usleep(value.doubleValue * 1e6);
        } else {
            Send(hub, HubFakePacket, BytesFromHex(line));
        }
    }
    usleep(200000); // the hub must read everything before this program ends
}

int main(int count, char **words) {
    @autoreleasepool {
        NSString *command = count > 1 ? @(words[1]) : @"";
        if ([command isEqual:@"list"]) {
            ListDevices();
        } else if ([command isEqual:@"watch"] && count == 3) {
            Watch(ConnectToHub(), atof(words[2]));
        } else if ([command isEqual:@"send"] && count > 2) {
            int hub = ConnectToHub();
            for (int i = 2; i < count; i++) {
                Send(hub, HubSend, BytesFromHex(@(words[i])));
                usleep(150000);
            }
            Watch(hub, 3);
        } else if ([command isEqual:@"fake"] && count == 3) {
            PlayFile(ConnectToHub(), @(words[2]));
        } else {
            printf("pods list | watch SECONDS | send HEX… | fake FILE\n");
            return 1;
        }
    }
    return 0;
}
