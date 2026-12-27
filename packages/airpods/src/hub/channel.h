// The control channel to the AirPods: its state, the packets to send, and the packets received.
#pragma once
#include <stdint.h>

// The server gives these functions to the channel. The channel calls them with its mutex locked.
typedef struct {
    void (*broadcast)(int exceptClient, uint8_t type, const void *data, int length);
    void (*tell)(int client, uint8_t type, const void *data, int length);
} ChannelListener;

void ChannelStart(ChannelListener listener);

// Do what a client asks for. `type` is one of the client messages in hub_protocol.h.
void ChannelHandle(int client, uint8_t type, const uint8_t *data, int length);

// Tell a new client the current state: is the channel open, and the last packet of each kind.
// The caller must hold the mutex.
void ChannelReplay(int client);

void ChannelMutexLock(void);
void ChannelMutexUnlock(void);
