// The functions of the Bluetooth stack that the hub calls.
//
// iOS 6 has no public function to open an L2CAP channel. But BTServer contains a full Bluetooth
// stack, and uses it for keyboards and music. The hub is in the same process, so it can call the
// functions of this stack directly. The hub changes only one function, see StackChangeMedia.
#pragma once
#include <stdbool.h>
#include <stdint.h>

typedef uint16_t ChannelID;
typedef void (*ConnectedCallback)(ChannelID channel, uint16_t outMTU, uint16_t inMTU, int result);
typedef void (*ClosedCallback)(ChannelID channel, int reason);
typedef void (*DataCallback)(ChannelID channel, const uint8_t *data, uint16_t length);
typedef void (*WrittenCallback)(ChannelID channel, void *buffer, uint16_t length, int result);

// Find the functions in this process. Return false if this is not a BTServer that we know.
bool StackFind(void);

// Hold this lock during each call below. The stack also holds it when it calls a callback.
void StackLock(void);
void StackUnlock(void);

// These functions return 0 if there is no error.
int StackConnect(ConnectedCallback connected, ClosedCallback closed, DataCallback data, int psm,
                 const uint8_t address[6], ChannelID *channel, const uint32_t *security);
int StackDisconnect(ChannelID channel);
int StackSend(ChannelID channel, const uint8_t *data, int length, WrittenCallback written);
void StackFreeBuffer(void *buffer); // the callback `written` must do this

// A packet of music before the stack sends it. The first 12 bytes are its RTP header.
typedef struct {
    uint8_t version, type;
    uint8_t number[2]; // big-endian, as the two values below
    uint8_t time[4];
    uint8_t source[4];
    uint8_t sbcFrames; // 0 if the music is AAC
} MediaPacket;

// Call `change` for each packet of music. Return false if Substrate is missing.
bool StackChangeMedia(void (*change)(MediaPacket *packet));
