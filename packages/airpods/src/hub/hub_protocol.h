// The messages between the hub (in BTServer) and its clients (SpringBoard, Settings, `pods`).
//
// A message has this form: type (1 byte), length (2 bytes, little endian), data.
#pragma once

#ifndef HUB_SOCKET // the tests use a different path
#define HUB_SOCKET "/var/tmp/dev.alass.airpods.sock"
#endif
#define HUB_HEADER_SIZE 3
#define HUB_MAX_DATA 2048

enum {
    // From a client to the hub
    HubConnect = 'C', // Open the control channel. Data: 6 bytes, the address.
    HubClose = 'X',   // Close the channel. No data.
    HubSend = 'S',    // Send one packet to the AirPods.
    HubNote = 'N',    // Write a text to the log file of the hub.

    // For tests without AirPods. The hub acts as if the AirPods did this.
    HubFakeOpen = 'J',   // Data: the same as HubOpened.
    HubFakePacket = 'I', // Data: one packet.
    HubFakeClose = 'K',  // Data: the reason (2 bytes) or nothing.

    // From the hub to its clients
    HubOpened = 'O', // Data: 6 bytes address, 2 bytes maximum packet size.
    HubFailed = 'F', // The channel did not open. Data: 2 bytes, the error of the stack.
    HubClosed = 'D', // Data: 2 bytes, the reason.
    HubPacket = 'P', // Data: one packet from the AirPods, or a setting that another client changed.
};
